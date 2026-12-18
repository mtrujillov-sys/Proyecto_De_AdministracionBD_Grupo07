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
  // y rechaza los archivos que no son del tipo elegido (atributo accept)
  document.querySelectorAll('[data-zona-archivo]').forEach(z => {
    const i = z.querySelector('input[type=file]'), t = z.querySelector('[data-nombre-archivo]'), ini = t.textContent;
    const valido = f => { const acc = (i.accept || '').split(',').map(x => x.trim().toLowerCase()).filter(Boolean);
      return !acc.length || acc.some(x => f.name.toLowerCase().endsWith(x)); };
    const pinta = () => {
      const f = i.files[0];
      if (f && !valido(f)) { i.value = ''; t.textContent = 'Ese archivo no es del tipo elegido (' + i.accept.replaceAll(',', ', ') + ')'; z.classList.add('rechazado'); z.classList.remove('elegido'); return; }
      t.textContent = f ? f.name : ini; z.classList.remove('rechazado'); z.classList.toggle('elegido', !!f);
    };
    z.reiniciar = () => { i.value = ''; t.textContent = ini; z.classList.remove('elegido', 'rechazado'); };
    i.addEventListener('change', pinta);
    ['dragenter', 'dragover'].forEach(e => z.addEventListener(e, ev => { ev.preventDefault(); z.classList.add('encima'); }));
    ['dragleave', 'drop'].forEach(e => z.addEventListener(e, () => z.classList.remove('encima')));
    z.addEventListener('drop', ev => { ev.preventDefault(); if (ev.dataTransfer.files.length) { i.files = ev.dataTransfer.files; pinta(); } });
  });

  // "¿Qué vas a subir?": la opción elegida se pinta de azul y el selector de archivos
  // solo muestra ese tipo (Word, PDF, PowerPoint). "Enlace" cambia el archivo por un campo de enlace.
  document.querySelectorAll('[data-tipo-subida]').forEach(c => {
    const zona = c.querySelector('[data-solo-archivo]'), enlace = c.querySelector('[data-solo-enlace]');
    const archivo = zona.querySelector('input[type=file]'), url = enlace.querySelector('input'), ayuda = zona.querySelector('[data-ayuda-archivo]');
    const obligatorio = archivo.required || url.required;
    const aplica = (cambio) => {
      const r = c.querySelector('input[name=tipo]:checked'); if (!r) return;
      c.querySelectorAll('.tipo-chip').forEach(l => l.classList.toggle('elegido', l.contains(r)));
      const esEnlace = r.value === 'ENLACE';
      zona.hidden = esEnlace; enlace.hidden = !esEnlace;
      archivo.required = obligatorio && !esEnlace; url.required = obligatorio && esEnlace;
      if (!esEnlace) { archivo.accept = r.dataset.accept; ayuda.textContent = r.dataset.ayuda; }
      if (cambio && zona.reiniciar) zona.reiniciar();
      if (cambio && esEnlace) url.focus();
    };
    c.querySelectorAll('input[name=tipo]').forEach(r => r.addEventListener('change', () => aplica(true)));
    aplica(false);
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
