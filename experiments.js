// These scheduler traces run the bundled guest in fresh machines.
function schedule(op){
  const guest=new Machine(),timeline=[],finish={}
  const bursts=[0,1,2].map(i=>guest.mem[firmware.labels.initial+i])
  for(let i=0;i<bursts.reduce((a,b)=>a+b,0);i++){
    const name=guest.command(op).split('\r\n')[1]
    timeline.push(name)
    finish[name]=i+1
  }
  const turnaround=Object.values(finish).reduce((a,b)=>a+b,0)
  return {timeline,finish,waiting:(turnaround-timeline.length)/3,turnaround:turnaround/3}
}

// This is a reference-string experiment. Real mode has no hardware page tables.
function pages(refs,count,algorithm){
  let frames=[],last=new Map(),fifo=0,faults=0
  return refs.map((page,t)=>{
    const hit=frames.includes(page)
    let victim=null
    if(!hit){
      faults++
      if(frames.length<count)frames.push(page)
      else{
        let k=fifo
        if(algorithm==='FIFO')fifo=(fifo+1)%count
        else{
          const priorities=frames.map(p=>{
            if(algorithm==='LRU')return -last.get(p)
            const next=refs.indexOf(p,t+1)
            return next<0?Infinity:next
          })
          k=priorities.indexOf(Math.max(...priorities))
        }
        victim=frames[k]
        frames[k]=page
      }
    }
    last.set(page,t)
    return {page,hit,victim,frames:[...frames],faults}
  })
}
