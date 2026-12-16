-- 04_vistas.sql
-- Vistas V08 a V10. Módulo Documentos (Mayummy)
-- Las pruebas están comentadas al final de cada elemento: se ejecutan una por una.

-- V08. vw_documentos_detalle
CREATE OR REPLACE VIEW vw_documentos_detalle AS
SELECT d.id_documento, d.titulo, d.nombre_archivo,
       u.nombres AS tutor, c.nombre AS categoria,
       p.nombre AS periodo, ca.nombre AS carrera,
       d.fecha_subida, d.anulado
FROM documento d
JOIN usuario u USING (id_usuario)
JOIN categoria_documental c USING (id_categoria)
JOIN periodo p USING (id_periodo)
JOIN carrera ca ON ca.id_carrera = d.id_carrera;

-- PRUEBA V08
-- SELECT * FROM vw_documentos_detalle ORDER BY fecha_subida DESC LIMIT 10;

-- V09. vw_documentos_carrera_periodo
CREATE OR REPLACE VIEW vw_documentos_carrera_periodo AS
SELECT ca.nombre AS carrera, p.nombre AS periodo,
       count(*) AS total_documentos
FROM documento d
JOIN carrera ca USING (id_carrera)
JOIN periodo p USING (id_periodo)
WHERE NOT d.anulado
GROUP BY ca.id_carrera, ca.nombre, p.id_periodo, p.nombre;

-- PRUEBA V09
-- SELECT * FROM vw_documentos_carrera_periodo ORDER BY total_documentos DESC;

-- V10. vw_ranking_tutores
CREATE OR REPLACE VIEW vw_ranking_tutores AS
SELECT rank() OVER (ORDER BY count(d.id_documento) DESC) AS puesto,
       u.nombres AS tutor,
       count(d.id_documento) AS total_documentos
FROM usuario u
JOIN rol r USING (id_rol)
LEFT JOIN documento d ON d.id_usuario = u.id_usuario AND NOT d.anulado
WHERE r.nombre = 'tutor'
GROUP BY u.id_usuario, u.nombres
ORDER BY puesto, tutor;

-- PRUEBA V10
-- SELECT * FROM vw_ranking_tutores LIMIT 10;

