-- demo_mayummy_elementos.sql
-- Demostración en vivo del elemento de Mayummy: T09 trg_bloquear_periodo_cerrado.
--
-- Caso real: nadie puede guardar documentos en un periodo cerrado,
-- ni siquiera escribiendo directo en la base de datos sin pasar por la aplicación.
--
-- En el SQL Editor de Supabase: seleccionar cada paso y pulsar Run (Ctrl+Enter) para ejecutar solo ese paso.
-- Los pasos marcados con "ERROR ESPERADO" deben fallar: eso demuestra la validación.

-- ---------- Paso 1. Ver los periodos y su estado ----------
SELECT id_periodo, nombre, fecha_inicio, fecha_fin, estado FROM periodo ORDER BY fecha_inicio;

-- ---------- Paso 2. Crear un periodo cerrado para la demostración ----------
INSERT INTO periodo (nombre, fecha_inicio, fecha_fin, estado)
VALUES ('Demo cerrado 2019-1', DATE '2019-01-07', DATE '2019-06-28', 'CERRADO');
-- Resultado: INSERT 0 1 (periodo en estado CERRADO)

-- ---------- Paso 3. T09: intentar guardar un documento en el periodo cerrado (ERROR ESPERADO) ----------
INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes,
                       id_usuario, id_periodo, id_categoria, id_carrera)
SELECT 'Informe fuera de tiempo', 'informe.pdf', 'uploads/informe.pdf', 'PDF', 1024,
       u.id_usuario,
       (SELECT id_periodo FROM periodo WHERE nombre = 'Demo cerrado 2019-1'),
       (SELECT id_categoria FROM categoria_documental ORDER BY id_categoria LIMIT 1),
       u.id_carrera
FROM usuario u
WHERE u.correo = 'tutor1@prueba.edu.ec';
-- Resultado: ERROR: No se pueden subir documentos a un periodo cerrado

-- ---------- Paso 4. Comprobar que no se guardó nada ----------
SELECT count(*) AS documentos_en_periodo_cerrado
FROM documento
WHERE id_periodo = (SELECT id_periodo FROM periodo WHERE nombre = 'Demo cerrado 2019-1');
-- Resultado: 0

-- ---------- Paso 5. Limpieza (después de la demostración) ----------
DELETE FROM periodo WHERE nombre = 'Demo cerrado 2019-1';
