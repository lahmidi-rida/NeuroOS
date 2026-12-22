// Narrow, instruction-level simulator for the linked NeuroOS image.
// Flat segment zero, BIOS stubs and only the flags used by this kernel.
class Machine {
  constructor(sector=new Uint8Array(1024)){
    this.disk=sector
    this.mem=new Uint8Array(65536)
    this.mem.set(firmware.image.slice(0,512),0x7c00)
    this.r=Object.fromEntries('ax bx cx dx si di bp sp ds es ss'.split(' ').map(k=>[k,0]))
    this.pc=0x7c00
    this.out=''
    this.z=this.c=false
    this.steps=0
    this.keys=[]
    this.run()
  }
  width(x){return /^[abcd][lh]$|^BYTE/.test(x)?255:65535}
  address(x){
    const expr=x.replace(/^(BYTE|WORD|DWORD) PTR /,'').replace(/^(ds|es|cs):/,'').replace(/[[\]]/g,'')
    let a=0
    for(const t of expr.match(/[+-]?[^+-]+/g)){
      const v=t.replace(/^[+-]/,'')
      a+=(t[0]==='-'?-1:1)*(this.r[v]??Number(v))
    }
    if(!Number.isFinite(a))throw Error('Bad address '+x)
    return a&65535
  }
  word(i){return this.mem[i]|this.mem[(i+1)&65535]<<8}
  put(i,v){this.mem[i]=v;this.mem[(i+1)&65535]=v>>8}
  get(x){
    if(x in this.r)return this.r[x]
    if(/^[abcd][lh]$/.test(x))return (this.r[x[0]+'x']>>(x[1]==='h'?8:0))&255
    if(x.startsWith('0x0:'))return Number(x.slice(4))
    if(Number.isFinite(Number(x)))return Number(x)
    return this.word(this.address(x))&this.width(x)
  }
  set(x,v){
    v&=this.width(x)
    if(x in this.r)this.r[x]=v
    else if(/^[abcd][lh]$/.test(x)){
      const k=x[0]+'x',h=x[1]==='h'
      this.r[k]=h?(this.r[k]&255)|(v<<8):(this.r[k]&65280)|v
    }else if(this.width(x)===255)this.mem[this.address(x)]=v
    else this.put(this.address(x),v)
  }
  push(v){this.r.sp-=2;this.put(this.r.sp,v)}
  pop(){const v=this.word(this.r.sp);this.r.sp+=2;return v}
  command(line){
    if(line[0]==='v')return 'Use the browser desktop below.'
    if(this.halted)return ''
    const start=this.out.length
    this.keys=Array.from(line+'\r',c=>c.charCodeAt(0))
    this.run()
    return this.out.slice(start)
  }
  run(){
    const r=this.r
    for(let budget=0;budget<150000;budget++){
      if(this.pc===firmware.labels.busy_task && (this.cycles=(this.cycles||0)+1)%16===0){
        this.push(0x202);this.push(0);this.push(this.pc);this.pc=this.word(0x20)
      }
      const instr=firmware.code[this.pc]
      if(!instr)throw Error('Missing instruction '+this.pc.toString(16))
      const [next,op,a,b]=instr
      const pc=this.pc
      this.pc=next
      this.steps++
      const A=()=>this.get(a), B=()=>this.get(b)
      switch(op){
        case 'out':case 'cli':case 'sti':case 'cld':break
        case 'mov':this.set(a,B());break
        case 'push':this.push(A());break
        case 'pop':this.set(a,this.pop());break
        case 'pushf':this.push(Number(this.c)+2*Number(this.z));break
        case 'popf':{const f=this.pop();this.c=!!(f&1);this.z=!!(f&2);break}
        case 'pusha':for(const v of [r.ax,r.cx,r.dx,r.bx,r.sp,r.bp,r.si,r.di])this.push(v);break
        case 'popa':for(const k of ['di','si','bp',null,'bx','dx','cx','ax']){
          const v=this.pop();if(k)r[k]=v
        }break
        case 'iret':this.pc=this.pop();this.pop();this.pop();break
        case 'call':if(a.startsWith('DWORD')){this.pop();break}this.push(next);this.pc=A();break
        case 'ret':this.pc=this.pop();break
        case 'jmp':
          if(a.startsWith('DWORD')){
            if(!this.resume)throw Error('Unexpected IRQ chain')
            this.pc=this.resume;this.resume=0
          }else this.pc=A()
          break
        case 'je':case 'jne':case 'jb':case 'jae':case 'ja':
          if(({je:this.z,jne:!this.z,jb:this.c,jae:!this.c,ja:!this.z&&!this.c})[op])this.pc=A()
          break
        case 'loop':r.cx=(r.cx-1)&65535;if(r.cx)this.pc=A();break
        case 'not':this.set(a,~A());break
        case 'rol':this.set(a,(A()<<B())|(A()>>>(16-B())));break
        case 'cmp':case 'sub':case 'add':case 'inc':case 'dec':case 'test':
        case 'or':case 'xor':case 'and':case 'shl':{
          const x=A(),y=b?B():1,mask=this.width(a)
          const v=({cmp:x-y,sub:x-y,add:x+y,inc:x+1,dec:x-1,test:x&y,or:x|y,xor:x^y,and:x&y,shl:x<<y})[op]
          this.z=(v&mask)===0
          if(op!=='inc'&&op!=='dec')this.c=v<0||v>mask
          if(op!=='cmp'&&op!=='test')this.set(a,v)
          break
        }
        case 'lods':this.set('al',this.mem[r.si++]);break
        case 'stos':this.mem[r.di++]=r.ax;break
        case 'rep':
          while(r.cx){this.mem[r.di++]=a.startsWith('movs')?this.mem[r.si++]:r.ax;r.cx--}
          break
        case 'hlt':this.halted=true;return
        case 'int':
          if(A()===16){
            if((r.ax>>8)===14)this.out+=String.fromCharCode(r.ax&255)
          }else if(A()===22){
            if(!this.keys.length){this.pc=pc;return}
            r.ax=this.keys.shift()
            this.resume=next;this.pc=this.word(0x24)
          }else if(A()===19){
            this.c=false
            if(r.ax===0x208&&r.cx===2)this.mem.set(firmware.image.slice(512),r.bx)
            else if(r.ax===0x301&&[10,11].includes(r.cx))this.disk.set(this.mem.slice(r.bx,r.bx+512),(r.cx-10)*512)
            else if(r.ax===0x201&&[10,11].includes(r.cx))this.mem.set(this.disk.slice((r.cx-10)*512,(r.cx-9)*512),r.bx)
            else this.c=true
          }else throw Error('Unexpected interrupt')
          break
        default:throw Error('Unsupported '+op)
      }
    }
    throw Error('Instruction budget exceeded')
  }
}
