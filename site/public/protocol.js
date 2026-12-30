const film = document.querySelector('video');
document.querySelector('#play').addEventListener('click', event => {
  event.preventDefault();
  film.scrollIntoView({block:'center'});
  film.focus({preventScroll:true});
  film.play().catch(() => {}); // The native controls remain available.
});

const views = document.querySelectorAll('.switcher button');
document.querySelector('.switcher').hidden = false;
for (const button of views) {
  button.addEventListener('click', () => {
    for (const view of views) {
      const active = view === button;
      view.setAttribute('aria-pressed',String(active));
      document.getElementById(view.getAttribute('aria-controls')).hidden = !active;
    }
  });
}

// A complete graph has n(n-1)/2 sessions. Highlight only the sender's n-1.
const members = document.querySelector('#members');
const graph = document.querySelector('#graph');
const network = document.querySelector('#network');
const svg = (tag, attrs, text) => {
  const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
  for (const [key, value] of Object.entries(attrs)) el.setAttribute(key, value);
  if (text) el.textContent = text;
  return el;
};
function draw() {
  const n = members.valueAsNumber;
  const points = Array.from({length:n}, (_, index) => {
    const angle = Math.PI + index * 2 * Math.PI / n;
    return [Math.cos(angle)*145, Math.sin(angle)*145];
  });
  const parts = document.createDocumentFragment();
  const lines = svg('g', {stroke:'#476dba', 'stroke-width':.85, opacity: Math.min(.52, 6/n)});
  for(let i=1;i<n;i++) {
    const [x1,y1] = points[i];
    for (const [x2,y2] of points.slice(i+1)) {
      lines.append(svg('line',{x1,y1,x2,y2}));
    }
  }
  parts.append(lines);
  const [x1,y1] = points[0];
  for (const [x2,y2] of points.slice(1)) {
    parts.append(svg('line',{x1,y1,x2,y2,stroke:'#1e4db3','stroke-width':1.8,class:'route'}));
  }
  points.forEach(([cx,cy], i) => {
    parts.append(svg('circle',{cx,cy,r:i ? 5 : 8,fill:i ? '#1d47ac' : '#b1361f',stroke:'#faf9f4','stroke-width':1.8}));
    if (i && n <= 18) {
      const label=svg('text',{x:cx*1.115,y:cy*1.115+4,'text-anchor':'middle'},'v');
      label.append(svg('tspan',{'font-size':10,dy:3},i.toString()));
      parts.append(label);
    }
  });
  parts.append(svg('path',{d:'M-157 0h-24',stroke:'#b1361f'}));
  parts.append(svg('text',{x:-187,y:4,'text-anchor':'end',class:'sender'},'Sender'));
  network.replaceChildren(parts);
  document.querySelector('#count').value=n;
  const pairs=n*(n-1)/2;
  const result=n===2 ? 'One private pair. One encrypted copy for the recipient.' :
    pairs+' private pairs. Each of your '+(n-1)+' recipients gets a separately encrypted copy.';
  document.querySelector('#result').textContent=result;
  graph.setAttribute('aria-label',result);
  members.setAttribute('aria-valuetext',n+' members');
}
members.addEventListener('input', draw);
draw();
document.querySelector('.controls').hidden = false;
