-- demo_mayummy_elementos.sql · Elemento de Mayummy: T09 trg_bloquear_periodo_cerrado
-- Supabase no muestra los mensajes NOTICE: por eso cada paso termina con un SELECT que se ve en la tabla de resultados.
-- Cómo ejecutar: seleccionar TODO el bloque del paso (desde "Paso N" hasta antes del siguiente) y Ctrl+Enter.
-- Los pasos con ERROR ESPERADO deben mostrar el error en rojo.

-- ===== Paso 0. Comprobar que el elemento existe en Supabase =====
SELECT 'T09 trigger' AS elemento, tgname AS nombre FROM pg_trigger WHERE tgname = 'trg_bloquear_periodo_cerrado';

-- ===== Paso 1. Ver los periodos y su estado =====
SELECT id_periodo, nombre, fecha_inicio, fecha_fin, estado FROM periodo ORDER BY fecha_inicio;

-- ===== Paso 2. Crear un periodo cerrado para la demostración =====
INSERT INTO periodo (nombre, fecha_inicio, fecha_fin, estado)
VALUES ('Demo cerrado 2019-1', DATE '2019-01-07', DATE '2019-06-28', 'CERRADO')
RETURNING id_periodo, nombre, estado;
-- Sale: 1 fila, Demo cerrado 2019-1, CERRADO

-- ===== Paso 3. T09: guardar un documento en el periodo cerrado, directo en la base (ERROR ESPERADO) =====
INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes,
                       id_usuario, id_periodo, id_categoria, id_carrera)
SELECT 'Informe fuera de tiempo', 'informe.pdf', 'uploads/informe.pdf', 'PDF', 1024,
       u.id_usuario,
       (SELECT id_periodo FROM periodo WHERE nombre = 'Demo cerrado 2019-1'),
       (SELECT id_categoria FROM categoria_documental ORDER BY id_categoria LIMIT 1),
       u.id_carrera
FROM usuario u
WHERE u.correo = 'tutor1@prueba.edu.ec';
-- Sale: ERROR: No se pueden subir documentos a un periodo cerrado

-- ===== Paso 4. Comprobar que no se guardó nada =====
SELECT count(*) AS documentos_en_periodo_cerrado
FROM documento
WHERE id_periodo = (SELECT id_periodo FROM periodo WHERE nombre = 'Demo cerrado 2019-1');
-- Sale: 0

-- ===== Paso 5. Limpieza (después de la demostración) =====
DELETE FROM periodo WHERE nombre = 'Demo cerrado 2019-1';
SELECT count(*) AS periodos_demo_que_quedan FROM periodo WHERE nombre = 'Demo cerrado 2019-1';
-- Sale: 0
