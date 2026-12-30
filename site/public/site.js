const film = document.querySelector('video');
document.querySelector('#play').addEventListener('click', event => {
  event.preventDefault();
  film.scrollIntoView({block:'center'});
  film.focus({preventScroll:true});
  film.play().catch(() => {}); // The native controls remain available.
});

const views = document.querySelectorAll('.switcher button');
for (const button of views) {
  button.addEventListener('click', () => {
    for (const view of views) {
      const active = view === button;
      view.setAttribute('aria-pressed',String(active));
      document.getElementById(view.getAttribute('aria-controls')).hidden = !active;
    }
  });
}
