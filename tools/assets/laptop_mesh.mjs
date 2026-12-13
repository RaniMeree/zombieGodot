import fs from 'node:fs'
import {MeshoptSimplifier as opt} from 'meshoptimizer'
await opt.ready
const file=process.argv[2]
const data=fs.readFileSync(file)
let offset=0
const result=[]
function write(bytes) {
  const size=Buffer.alloc(4)
  size.writeUInt32LE(bytes.length)
  result.push(size,bytes)
}
while(offset<data.length) {
  const arrays=Array.from({length:6},()=>{
    const size=data.readUInt32LE(offset)
    offset+=4
    const bytes=data.subarray(offset,offset+size)
    offset+=size
    return bytes
  })
  const pos=new Float32Array(arrays[0].buffer,arrays[0].byteOffset,arrays[0].length/4)
  const idx=new Uint32Array(arrays[5].buffer,arrays[5].byteOffset,arrays[5].length/4)
  // Limit geometric error in metres. Keep original UV and color seams.
  const [cut]=opt.simplify(idx,pos,3,Math.floor(idx.length/18)*3,0.018,['ErrorAbsolute','Prune'])
  // Divide only the heaviest city batches so the frustum can reject side streets.
  const source=cut.length?cut:idx
  const cells=new Map()
  for(let i=0;i<source.length;i+=3) {
    const v=source[i]*3
    const key=source.length>150000 ? Math.floor(pos[v]/32)+','+Math.floor(pos[v+2]/32) : 'all'
    if(!cells.has(key)) cells.set(key,[])
    cells.get(key).push(source[i],source[i+1],source[i+2])
  }
  const header=Buffer.alloc(4)
  header.writeUInt32LE(cells.size)
  result.push(header)
  for(const cell of cells.values()) {
  const indices=Uint32Array.from(cell)
  const [far]=opt.simplify(indices,pos,3,Math.floor(indices.length/18)*3,0.09,['Sparse','Permissive','Prune','ErrorAbsolute','LockBorder'])
  const [map,count]=opt.compactMesh(indices)
  for(const a of arrays.slice(0,5)) {
    const stride=a.length/(pos.length/3)
    const out=Buffer.alloc(count*stride)
    if(stride) for(let j=0;j<map.length;j++) if(map[j]<count)
      a.copy(out,map[j]*stride,j*stride,(j+1)*stride)
    write(out)
  }
  write(Buffer.from(indices.buffer,indices.byteOffset,indices.byteLength))
  for(let i=0;i<far.length;i++) far[i]=map[far[i]]
  write(Buffer.from(far.buffer,far.byteOffset,far.byteLength))
  }
}
fs.writeFileSync(file,Buffer.concat(result))
