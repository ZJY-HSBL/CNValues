/* Client-side PNG export. Reads the original rendered results; never recalculates scores. */
(() => {
  'use strict';
  const axes = [
    ['经济','平等','市场','econ','equality','market','#b76560','#d7bd82'],
    ['政治','自由','权威','govt','liberty','authority','#5a82a2','#b6a28c'],
    ['社会','进步','传统','scty','progress','tradition','#8779aa','#85b0b7'],
    ['环境','生态','生产','envo','ecology','production','#739b80','#b3bac2']
  ];
  const $id = id => document.getElementById(id);
  const text = id => ($id(id)?.textContent || '').trim();
  function readResult() {
    const params = new URLSearchParams(location.search ? location.search.slice(1) : location.hash.slice(1));
    const values = axes.map(([title,left,right,key,lid,rid,fill,track]) => {
      const raw = params.get(key), n = Number(raw);
      if (raw === null || !raw.trim() || !Number.isFinite(n) || n < 0 || n > 100 ||
          text('percent-'+lid) !== n+'%' || text('percent-'+rid) !== (100-n)+'%')
        throw new Error('请先完成测试，再保存结果。');
      return {title,left,right,n,label:text('label-'+key),fill,track};
    });
    const ideology = text('ideology-label');
    if (!ideology) throw new Error('测试结果尚未加载，请稍后重试。');
    const tags = [...document.querySelectorAll('#special-row > div:not(.hide)')].map(el => ({
      name: el.querySelector('span')?.textContent.trim() || '',
      image: el.querySelector('img'),
      opacity: Number(el.querySelector('img')?.style.opacity.replace('%','') || 100) / (el.querySelector('img')?.style.opacity.includes('%') ? 100 : (el.querySelector('img')?.style.opacity ? 1 : 100))
    })).filter(t => t.name);
    return {values,ideology,tags};
  }
  const font = (size,weight=400) => weight+' '+size+'px system-ui, "PingFang SC", "Microsoft YaHei", sans-serif';
  function wrap(ctx,s,max) {
    const lines=[]; let line='';
    for (const ch of String(s)) {
      if (line && ctx.measureText(line+ch).width>max) {lines.push(line);line='';}
      line+=ch;
    }
    if(line) lines.push(line);
    return lines;
  }
  function rect(ctx,x,y,w,h,r,fill) {
    if(w<=0 || h<=0) return;
    r=Math.min(r,w/2,h/2);
    ctx.beginPath();ctx.moveTo(x+r,y);ctx.arcTo(x+w,y,x+w,y+h,r);
    ctx.arcTo(x+w,y+h,x,y+h,r);ctx.arcTo(x,y+h,x,y,r);ctx.arcTo(x,y,x+w,y,r);
    ctx.closePath();ctx.fillStyle=fill;ctx.fill();
  }
  function draw(ctx,s,x,y,size,weight=400,color='#172b3a',align='left'){
    ctx.font=font(size,weight);ctx.textAlign=align;ctx.fillStyle=color;ctx.fillText(s,x,y);
  }
  async function render(data) {
    if(document.fonts?.ready) await document.fonts.ready;
    const c=document.createElement('canvas');c.width=1080;
    let ctx=c.getContext('2d');
    if(!ctx) throw new Error('当前浏览器无法生成图片。');
    ctx.font=font(54,750);
    const ideologyLines=wrap(ctx,data.ideology,864);
    const heroH=110+ideologyLines.length*68, heroY=222;
    const axesY=heroY+heroH+26, axesH=555, tagsY=axesY+axesH+26;
    ctx.font=font(27,550);
    const tags=data.tags.map(t=>({...t,lines:wrap(ctx,t.name,190)}));
    const rows=[];for(let i=0;i<tags.length;i+=4)rows.push(tags.slice(i,i+4));
    const rowHeights=rows.map(row=>Math.max(...row.map(t=>t.lines.length))*36+84);
    const tagsH=rows.length?110+rowHeights.reduce((a,b)=>a+b,0)+20:154;
    c.height=tagsY+tagsH+108;ctx=c.getContext('2d');
    ctx.fillStyle='#f4f6f8';ctx.fillRect(0,0,c.width,c.height);
    draw(ctx,'CN Values',64,100,60,750);
    draw(ctx,'政治价值观测试结果',66,151,30,450,'#586976');
    draw(ctx,'cnvalues.haishengbulang.cn',66,190,25,400,'#586976');
    rect(ctx,60,heroY,960,heroH,24,'#ffffff');
    draw(ctx,'最接近的意识形态',96,heroY+58,28,550,'#586976');
    ideologyLines.forEach((line,i)=>draw(ctx,line,96,heroY+124+i*68,54,750,'#264e67'));
    rect(ctx,60,axesY,960,axesH,24,'#ffffff');
    draw(ctx,'四个基础维度',96,axesY+56,33,700);
    data.values.forEach((a,i)=>{
      const y=axesY+105+i*110;
      draw(ctx,a.title+' · '+a.label,96,y,30,650);
      draw(ctx,a.left+' '+a.n+'%',96,y+38,27,500,'#586976');
      draw(ctx,(100-a.n)+'% '+a.right,984,y+38,27,500,'#586976','right');
      rect(ctx,96,y+55,888,20,10,a.track);
      ctx.save();ctx.beginPath();ctx.rect(96,y+55,888*a.n/100,20);ctx.clip();
      rect(ctx,96,y+55,888,20,10,a.fill);ctx.restore();
    });
    rect(ctx,60,tagsY,960,tagsH,24,'#ffffff');
    draw(ctx,'特殊倾向',96,tagsY+57,33,700);
    if(!rows.length)draw(ctx,'本次未显示特殊倾向。',96,tagsY+111,27,400,'#586976');
    let y=tagsY+87;
    rows.forEach((row,i)=>{
      row.forEach((t,j)=>{
        const x=96+j*224;
        rect(ctx,x,y,212,rowHeights[i]-10,12,'#edf2f5');
        if(t.image?.complete && t.image.naturalWidth){
          ctx.save();ctx.globalAlpha=Math.max(0,Math.min(1,t.opacity));ctx.drawImage(t.image,x+82,y+10,48,48);ctx.restore();
        }
        t.lines.forEach((line,k)=>draw(ctx,line,x+106,y+91+k*36,27,550,'#264e67','center'));
      });
      y+=rowHeights[i];
    });
    draw(ctx,'仅供娱乐与交流参考 · 原版 CN Values Team',64,c.height-46,24,400,'#586976');
    return new Promise((resolve,reject)=>c.toBlob(blob=>blob?resolve(blob):reject(new Error('图片导出失败。')),'image/png'));
  }
  function init(){
    const button=$id('cn-export-image'), panel=$id('cn-export-preview'), preview=$id('cn-export-img');
    const download=$id('cn-export-download'), share=$id('cn-export-share'), status=$id('cn-export-status');
    if(!button||!panel||!preview||!download||!share||!status)return;
    let url=null,file=null;
    button.addEventListener('click',async()=>{
      button.disabled=true;status.textContent='正在生成图片…';
      try{
        const blob=await render(readResult());
        if(url)URL.revokeObjectURL(url);
        url=URL.createObjectURL(blob);
        const filename='cnvalues-result-'+new Date().toISOString().replace(/[:.]/g,'-')+'.png';
        file=typeof File==='function'?new File([blob],filename,{type:'image/png'}):null;
        preview.src=url;download.href=url;download.download=filename;
        share.hidden=!(file&&navigator.share&&navigator.canShare?.({files:[file]}));
        panel.hidden=false;status.textContent='图片已生成，可下载或长按保存。';
        panel.scrollIntoView({block:'nearest',behavior:'auto'});
      }catch(err){status.textContent=err.message||'生成图片失败，请重试。';}
      finally{button.disabled=false;}
    });
    share.addEventListener('click',async()=>{
      if(!file)return;
      try{await navigator.share({files:[file],title:'CN Values 测试结果'});}
      catch(err){if(err.name!=='AbortError')status.textContent='系统分享不可用，请下载图片。';}
    });
    window.addEventListener('pagehide',event=>{if(!event.persisted&&url)URL.revokeObjectURL(url);});
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})();
