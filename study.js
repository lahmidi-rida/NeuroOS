// Exercise the linked kernel's own save/load path, with a simulated BIOS.
const assert=require('node:assert/strict')
const fs=require('node:fs')
const script=fs.readFileSync('NeuroOS.html','utf8').split('<script>')[1].split('</script>')[0]
const {Machine,firmware}=new Function(script+';return {Machine,firmware}')()
function command(vm,s){return vm.command(s).split('\r\n')[1]}
function read(disk){
  const vm=new Machine(disk)
  assert.equal(command(vm,'l'),'OK')
  return Buffer.from(vm.mem.slice(firmware.labels.files,firmware.labels.files+512))
}
const vm=new Machine()
function snapshot(letter){
  for(let i=0;i<8;i++)assert.equal(command(vm,'w'+i+' '+letter.repeat(60)),'OK')
  assert.equal(command(vm,'s'),'OK')
  return Buffer.from(vm.disk)
}
snapshot('a')
const before=snapshot('b'),after=snapshot('c')
const prior=read(before),next=read(after)
assert.notDeepEqual(prior,next)
let old=0,fresh=0
for(let cut=0;cut<=512;cut++){
  const disk=Buffer.from(before)
  after.copy(disk,0,0,cut)
  const recovered=read(disk)
  if(recovered.equals(prior))old++
  else {assert.deepEqual(recovered,next);fresh++}
}
assert(old&&fresh)
for(let i=0;i<512;i++){
  const damaged=Buffer.from(after)
  damaged[i]^=1
  assert.deepEqual(read(damaged),prior)
}
const both=Buffer.from(after)
both[8]^=1;both[520]^=1
const restart=new Machine(both)
command(restart,'w0 keep')
assert.equal(command(restart,'l'),'ERR')
assert.equal(command(restart,'r0'),'keep')
console.log(JSON.stringify({prefixes:old+fresh,old,fresh,oneBitPerByte:512,bothInvalid:'RAM preserved'},null,2))
