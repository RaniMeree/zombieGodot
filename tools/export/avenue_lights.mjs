import {STREETS,ROAD_W} from '../../../ZombieGame/src/land.js'
import fs from 'node:fs'
const root='export_out/'
const key=(x,z)=>[x.toFixed(2),z.toFixed(2)].join('/')
const poles=new Set(fs.readdirSync(root).filter(x=>x.startsWith('tB_')&&x.endsWith('.boxes.json')).flatMap(x=>JSON.parse(fs.readFileSync(root+x))).filter(b=>b[6]===64&&Math.abs(b[2]-b[0]-.30)<.003&&Math.abs(b[3]-b[1]-.3)<.003).map(b=>key((b[0]+b[2])/2,(b[1]+b[3])/2)))
const lamps=[]
for(const s of STREETS.filter(s=>s.town==='B'&&s.kind==='asphalt')){
 const along=s.z0===s.z1, L=Math.hypot(s.x1-s.x0,s.z1-s.z0)
 for(let k=8,n=0;k<L-4;k+=22,n++){
   const sign=n%4===0?-1:n%4===2?1:0
   if(!sign) continue
   const x=s.x0+(s.x1-s.x0)*k/L+(along?0:sign*(ROAD_W.asphalt+2.4))
   const z=s.z0+(s.z1-s.z0)*k/L+(along?sign*(ROAD_W.asphalt+2.4):0)
   if(poles.has(key(x,z))) lamps.push([+(x-(along?0:sign*.55)).toFixed(2),3.24,+(z-(along?sign*.55:0)).toFixed(2),'#ffbd76',4.2,9.5])
 }
}
if (!lamps.length) throw Error('No matching lamp posts')
fs.writeFileSync('data/avenue_lights.json',JSON.stringify(lamps)+'\n')
