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

  // Buscador de tutores (Asignar tutor): busca en el servidor mientras se escribe,
  // con filtro por carrera. No se carga la lista completa de usuarios.
  document.querySelectorAll('[data-buscador-tutor]').forEach(b => {
    const id = b.querySelector('[data-tutor-id]'), q = b.querySelector('[data-tutor-q]'), car = b.querySelector('[data-tutor-carrera]');
    const res = b.querySelector('[data-tutor-resultados]'), elegido = b.querySelector('[data-tutor-elegido]'), busqueda = b.querySelector('[data-tutor-busqueda]');
    const ayuda = res.innerHTML;
    let reloj = null, pedido = 0;
    const texto = (etq, t) => { const e = document.createElement(etq); e.textContent = t; return e; };
    const elegir = t => {
      id.value = t.id;
      b.querySelector('[data-tutor-nombre]').textContent = t.nombre;
      b.querySelector('[data-tutor-detalle]').textContent = t.correo + (t.carrera ? ' · ' + t.carrera : '');
      elegido.hidden = false; busqueda.hidden = true;
    };
    const buscar = async () => {
      const termino = q.value.trim();
      if (termino.length < 2 && !car.value) { res.innerHTML = ayuda; return; }
      const n = ++pedido;
      res.innerHTML = '<p class="text-muted small mb-0">Buscando…</p>';
      const url = b.dataset.url + '?q=' + encodeURIComponent(termino) + '&carrera=' + encodeURIComponent(car.value);
      try {
        const lista = await (await fetch(url, { headers: { 'Accept': 'application/json' } })).json();
        if (n !== pedido) return;
        res.innerHTML = '';
        if (!lista.length) { res.append(texto('p', 'No se encontró ningún tutor.')); res.firstChild.className = 'text-muted small mb-0'; return; }
        lista.forEach(t => {
          const op = document.createElement('button');
          op.type = 'button'; op.className = 'opcion-tutor'; op.setAttribute('role', 'option');
          const d = document.createElement('div');
          d.append(texto('strong', t.nombre), texto('small', t.correo + (t.carrera ? ' · ' + t.carrera : '')));
          op.innerHTML = '<span class="avatar"><svg class="i"><use href="#i-user" /></svg></span>';
          op.append(d);
          op.addEventListener('click', () => elegir(t));
          res.append(op);
        });
        if (lista.length === 20) { res.append(texto('p', 'Se muestran los primeros 20. Escribe más letras para afinar.')); res.lastChild.className = 'text-muted small mb-0'; }
      } catch (e) { res.innerHTML = '<p class="text-danger small mb-0">No se pudo buscar. Intenta otra vez.</p>'; }
    };
    q.addEventListener('input', () => { clearTimeout(reloj); reloj = setTimeout(buscar, 250); });
    q.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); buscar(); } });
    car.addEventListener('change', buscar);
    b.querySelector('[data-tutor-cambiar]').addEventListener('click', () => {
      id.value = 0; elegido.hidden = true; busqueda.hidden = false; q.focus();
    });
    b.closest('form').addEventListener('submit', e => {
      if (!(+id.value > 0)) { e.preventDefault(); busqueda.hidden = false; q.focus(); res.innerHTML = '<p class="text-danger small mb-0">Busca y elige un tutor de la lista.</p>'; }
    });
  });

  // Miniaturas de documentos: la primera página del PDF se dibuja con PDF.js
  const miniaturas = document.querySelectorAll('[data-miniatura-pdf]');
  if (miniaturas.length) {
    const cargar = (() => { let p = null; return () => p ??= import('/lib/pdfjs/pdf.min.mjs').then(m => {
      m.GlobalWorkerOptions.workerSrc = '/lib/pdfjs/pdf.worker.min.mjs'; return m; }); })();
    const dibujar = async el => {
      try {
        const pdfjs = await cargar();
        const doc = await pdfjs.getDocument({ url: el.dataset.miniaturaPdf, disableAutoFetch: true, disableStream: true }).promise;
        const pag = await doc.getPage(1);
        const base = pag.getViewport({ scale: 1 }), escala = (el.clientWidth * (window.devicePixelRatio || 1)) / base.width;
        const vp = pag.getViewport({ scale: escala });
        const lienzo = document.createElement('canvas');
        lienzo.width = Math.floor(vp.width); lienzo.height = Math.floor(vp.height);
        await pag.render({ canvasContext: lienzo.getContext('2d'), viewport: vp }).promise;
        el.replaceChildren(lienzo); el.classList.add('lista');
        doc.destroy();
      } catch (e) { el.classList.add('sin-miniatura'); }
    };
    const obs = 'IntersectionObserver' in window ? new IntersectionObserver(es => es.forEach(x => {
      if (x.isIntersecting) { obs.unobserve(x.target); dibujar(x.target); } }), { rootMargin: '200px' }) : null;
    miniaturas.forEach(el => obs ? obs.observe(el) : dibujar(el));
  }
  // Miniatura guardada dentro del Word o PowerPoint (si el archivo la trae); si no, queda el ícono
  document.querySelectorAll('img[data-miniatura-office]').forEach(img => {
    img.addEventListener('load', () => img.parentElement.classList.add('lista'));
    img.addEventListener('error', () => img.remove());
    img.src = img.dataset.miniaturaOffice;
  });

  // Cierra el menú Administración al tocar fuera
  document.addEventListener('click', e => {
    document.querySelectorAll('details.menu-admin[open]').forEach(d => { if (!d.contains(e.target)) d.removeAttribute('open'); });
  });
});
