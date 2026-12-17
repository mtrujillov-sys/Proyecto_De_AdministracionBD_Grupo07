document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('.table-wrap').forEach(w => {
    const tb = w.querySelector('tbody'); if (!tb) return;
    const filas = () => [...tb.querySelectorAll('tr')].filter(r => !r.querySelector('td[colspan]'));
    let buscar = document.querySelector('[data-buscar]'), pie = null;
    if (!buscar) {
      const bar = document.createElement('div'); bar.className = 'toolbar';
      bar.innerHTML = '<input class="input search" placeholder="⌕　Buscar...">';
      w.before(bar); buscar = bar.firstChild;
    }
    if (!w.hasAttribute('data-nofooter')) {
      pie = document.createElement('div'); pie.className = 'pagination';
      w.after(pie);
    }
    const pinta = () => { if (!pie) return; const t = filas().length, v = filas().filter(r => r.style.display !== 'none').length;
      pie.innerHTML = '<span>Mostrando ' + (v ? '1 - ' + v : '0') + ' de ' + t + ' registros</span><span>‹　<button type="button" class="page">1</button>　›</span>'; };
    buscar.addEventListener('input', e => { const q = e.target.value.toLowerCase();
      filas().forEach(r => r.style.display = r.textContent.toLowerCase().includes(q) ? '' : 'none'); pinta(); });
    buscar.closest('form')?.addEventListener('submit', e => { if (e.submitter == null) e.preventDefault(); });
    pinta();
  });
  const m = document.getElementById('modal');
  if (m) {
    document.querySelectorAll('[data-preview]').forEach(b => b.addEventListener('click', () => {
      document.getElementById('mtit').textContent = b.dataset.titulo;
      document.getElementById('mfr').src = b.dataset.preview; m.classList.add('show'); }));
    const c = () => { m.classList.remove('show'); document.getElementById('mfr').src = 'about:blank'; };
    document.getElementById('mcerrar').addEventListener('click', c);
    m.addEventListener('click', e => { if (e.target === m) c(); });
  }
});
