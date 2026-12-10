// Theme switch; the choice is remembered on this device only.
document.querySelector('.theme').addEventListener('click', () => {
  const next = document.documentElement.dataset.theme === 'dark' ? 'light' : 'dark';
  document.documentElement.dataset.theme = next;
  localStorage.setItem('kaasi-theme', next);
});

// The header hides while scrolling down and returns on the way up.
const nav = document.querySelector('.nav');
let lastY = scrollY;
addEventListener('scroll', () => {
  const y = scrollY;
  if (Math.abs(y - lastY) < 6) return;
  nav.classList.toggle('away', y > lastY && y > 120);
  lastY = y;
}, { passive: true });

// A soft light under the mouse, and on the card beneath it.
if (matchMedia('(pointer: fine)').matches) {
  const root = document.documentElement.style;
  let frame = 0;
  addEventListener('pointermove', (e) => {
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(() => {
      root.setProperty('--mx', `${e.clientX}px`);
      root.setProperty('--my', `${e.clientY}px`);
    });
  });
  document.querySelectorAll('.spot').forEach((card) => {
    card.addEventListener('pointermove', (e) => {
      const r = card.getBoundingClientRect();
      card.style.setProperty('--x', `${e.clientX - r.left}px`);
      card.style.setProperty('--y', `${e.clientY - r.top}px`);
    });
  });
}

const time = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
const esc = (s) => s.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

// The tutorial cards.
const grid = document.getElementById('clips');
for (const t of TUTORIALS) {
  const card = document.createElement('button');
  card.type = 'button';
  card.className = `clip${t.wide ? ' wide' : ''}`;
  card.dataset.open = t.id;
  card.style.setProperty('--a', t.hue[0]);
  card.style.setProperty('--b', t.hue[1]);
  card.innerHTML = `<div class="frame">
      <i class="thumb-icon" style="--i:url(assets/icons/${t.icon}.svg)"></i>
      <strong class="thumb-title">${esc(t.thumb)}</strong>
      <div class="peek${t.wide ? ' peek-wide' : ''}"><img src="videos/${t.id}.jpg" alt="" loading="lazy"></div>
      <span class="play"></span><time>${time(t.length)}</time>
    </div><h3>${esc(t.title)}</h3><p>${esc(t.short)}</p>`;
  grid.append(card);
}

// The tutorial window: the video on one side, chapters and steps on the other.
const player = document.querySelector('.player');
const media = player.querySelector('.pl-media');
const chapters = player.querySelector('.chapters');
let video = null;

function open(id) {
  const t = TUTORIALS.find((x) => x.id === id);
  if (!t) return;
  if (player.open) player.close();
  player.classList.toggle('wide', !!t.wide);
  const src = `<video src="videos/${t.id}.mp4" poster="videos/${t.id}.jpg" controls playsinline preload="auto"></video>`;
  media.innerHTML = t.wide
    ? `<div class="monitor">${src}</div>`
    : `<div class="device"><div class="screen"><div class="status"><span>9:41</span><b></b><span class="sys"></span></div>${src}</div></div>`;
  video = media.querySelector('video');
  player.querySelector('h2').textContent = t.title;
  player.querySelector('.pl-meta').textContent = `${Math.round(t.length)} sec · ${t.chapters.length} chapters`;
  player.querySelector('.pl-desc').textContent = t.description;
  chapters.innerHTML = t.chapters.map((c) => `<li><button type="button" data-at="${c.at}"><time>${time(c.at)}</time><span>${esc(c.label)}</span></button></li>`).join('');
  chapters.style.setProperty('--p', 0);
  player.querySelector('.steps').innerHTML = t.steps.map((s) => `<li><span>${s}</span></li>`).join('');
  // A worked example below, for tutorials that have one.
  const sample = t.sample
    ? `<p class="pl-label">Example message</p><div class="sms">${t.sample}</div><p class="legend">${t.legend.map(([c, l]) => `<span><mark class="${c}"></mark>${l}</span>`).join('')}</p>`
    : '';
  const parts = (t.guide ?? []).map((g) => `<section class="guide-part"><h3><i class="ic" style="--i:url(assets/icons/${g.icon}.svg)"></i>${esc(g.title)}</h3><ol class="steps">${g.steps.map((s) => `<li><span>${s}</span></li>`).join('')}</ol></section>`).join('');
  player.querySelector('.pl-guide').innerHTML = sample + parts;
  video.addEventListener('timeupdate', mark);
  player.showModal();
  video.play().catch(() => {});
}

// Lights up the chapter being played.
function mark() {
  const buttons = [...chapters.querySelectorAll('button')];
  let now = null;
  for (const b of buttons) if (video.currentTime + 0.05 >= Number(b.dataset.at)) now = b;
  const i = buttons.indexOf(now);
  buttons.forEach((b, j) => {
    b.classList.toggle('now', j === i);
    b.classList.toggle('done', j < i);
  });
  // The line fills to the current chapter, and through it as it plays.
  const at = (j) => Number(buttons[j]?.dataset.at ?? video.duration);
  const part = i < 0 ? 0 : Math.min(1, (video.currentTime - at(i)) / Math.max(0.1, at(i + 1) - at(i)));
  const steps = Math.max(1, buttons.length - 1);
  chapters.style.setProperty('--p', Math.min(1, (Math.max(0, i) + (i < buttons.length - 1 ? part : 0)) / steps));
}

chapters.addEventListener('click', (e) => {
  const b = e.target.closest('button');
  if (!b || !video) return;
  video.currentTime = Number(b.dataset.at);
  video.play().catch(() => {});
});
document.addEventListener('click', (e) => {
  const b = e.target.closest('[data-open]');
  if (b) open(b.dataset.open);
});
player.querySelector('.close').addEventListener('click', () => player.close());
// A click outside the window closes it.
player.addEventListener('click', (e) => {
  const r = player.getBoundingClientRect();
  if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) player.close();
});
player.addEventListener('close', () => {
  video?.pause();
  media.innerHTML = '';
  video = null;
});

// A link like #watch-quick-split opens that tutorial.
const wanted = location.hash.match(/^#watch-(.+)$/);
if (wanted) open(wanted[1]);
