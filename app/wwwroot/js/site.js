document.addEventListener('DOMContentLoaded', () => {
  document.querySelectorAll('.table-wrap').forEach(w => {
    const tb = w.querySelector('tbody'); if (!tb) return;
    const filas = () => [...tb.querySelectorAll('tr')].filter(r => !r.querySelector('td[colspan]'));
    let buscar = document.querySelector('[data-buscar]'), pie = null;
    if (!buscar) {
      const bar = document.createElement('div'); bar.className = 'toolbar';
      bar.innerHTML = '<label class="buscador"><svg class="i"><use href="#i-search" /></svg><input class="input search" placeholder="Buscar..."></label>';
      w.before(bar); buscar = bar.querySelector('input');
    }
    if (!w.hasAttribute('data-nofooter')) {
      pie = document.createElement('div'); pie.className = 'pagination';
      w.after(pie);
    }
    const pinta = () => { if (!pie) return; const t = filas().length, v = filas().filter(r => r.style.display !== 'none').length;
      pie.innerHTML = '<span>Mostrando ' + (v ? '1 - ' + v : '0') + ' de ' + t + ' registros</span><span><button type="button" class="page">1</button></span>'; };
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

  // Tema claro / oscuro (se guarda en el navegador)
  document.querySelectorAll('[data-cambiar-tema]').forEach(b => b.addEventListener('click', () => {
    const raiz = document.documentElement, oscuro = raiz.dataset.tema !== 'oscuro';
    if (oscuro) raiz.dataset.tema = 'oscuro'; else delete raiz.dataset.tema;
    try { localStorage.setItem('tema', oscuro ? 'oscuro' : 'claro'); } catch (e) { }
  }));

  // Mostrar u ocultar la contraseña
  document.querySelectorAll('[data-ver-clave]').forEach(b => b.addEventListener('click', () => {
    const i = b.parentElement.querySelector('input'), ver = i.type === 'password';
    i.type = ver ? 'text' : 'password';
    b.querySelector('use').setAttribute('href', ver ? '#i-eye-off' : '#i-eye');
  }));

  // Zona para soltar el archivo: muestra el nombre del archivo elegido
  document.querySelectorAll('[data-zona-archivo]').forEach(z => {
    const i = z.querySelector('input[type=file]'), t = z.querySelector('[data-nombre-archivo]'), ini = t.textContent;
    const pinta = () => { const f = i.files[0]; t.textContent = f ? f.name : ini; z.classList.toggle('elegido', !!f); };
    i.addEventListener('change', pinta);
    ['dragenter', 'dragover'].forEach(e => z.addEventListener(e, ev => { ev.preventDefault(); z.classList.add('encima'); }));
    ['dragleave', 'drop'].forEach(e => z.addEventListener(e, () => z.classList.remove('encima')));
    z.addEventListener('drop', ev => { ev.preventDefault(); if (ev.dataTransfer.files.length) { i.files = ev.dataTransfer.files; pinta(); } });
  });

  // Selectores y archivos que envían el formulario al cambiar (periodo, tutoría, reemplazar formato)
  document.querySelectorAll('[data-auto-submit]').forEach(el => el.addEventListener('change', () => {
    if (el.type === 'file' && !el.files.length) return;
    if (el.name === 'periodo') { const a = el.form.querySelector('[name=asignacion]'); if (a) a.disabled = true; }
    el.form.submit();
  }));

  // Cierra el menú Administración al tocar fuera
  document.addEventListener('click', e => {
    document.querySelectorAll('details.menu-admin[open]').forEach(d => { if (!d.contains(e.target)) d.removeAttribute('open'); });
  });
});
