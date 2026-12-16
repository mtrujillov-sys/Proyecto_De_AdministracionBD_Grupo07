-- VISTAS V01 a V10 (Repositorio de Tutorias)
-- V01 a V04 (Roselyn) y V08, V09, V10 (Mayummy): definicion tal como esta guardada en Supabase.
-- (PostgreSQL guarda las vistas con parentesis y conversiones propias, por eso se ven asi.)
-- V05, V06, V07 (Kamila): tomadas de 04_vistas_kamila.sql.
-- Solo se acomodaron los saltos de linea y la sangria para que se pueda leer; las palabras son las mismas.


-- V01: vw_periodos_estado
CREATE OR REPLACE VIEW vw_periodos_estado AS
SELECT id_periodo, nombre, fecha_inicio, fecha_fin, estado AS estado_registrado,
       fn_estado_periodo(id_periodo) AS estado_calculado
FROM periodo p
ORDER BY fecha_inicio;


-- V02: vw_categorias_por_periodo
CREATE OR REPLACE VIEW vw_categorias_por_periodo AS
SELECT p.id_periodo, p.nombre AS periodo, c.id_categoria, c.nombre AS categoria, c.activa
FROM ((periodo p
JOIN periodo_categoria pc ON ((pc.id_periodo = p.id_periodo)))
JOIN categoria_documental c ON ((c.id_categoria = pc.id_categoria)))
ORDER BY p.id_periodo, c.nombre;


-- V03: vw_categorias_sin_uso
CREATE OR REPLACE VIEW vw_categorias_sin_uso AS
SELECT id_categoria, nombre, descripcion, activa
FROM categoria_documental c
WHERE (NOT (EXISTS ( SELECT 1
                     FROM periodo_categoria pc
                     WHERE (pc.id_categoria = c.id_categoria))))
ORDER BY nombre;


-- V04: vw_resumen_periodos
CREATE OR REPLACE VIEW vw_resumen_periodos AS
SELECT p.id_periodo, p.nombre AS periodo,
       COALESCE(cat.total, (0)::bigint) AS total_categorias,
       COALESCE(doc.total, (0)::bigint) AS total_documentos
FROM ((periodo p
LEFT JOIN ( SELECT periodo_categoria.id_periodo, count(*) AS total
            FROM periodo_categoria
            GROUP BY periodo_categoria.id_periodo) cat ON ((cat.id_periodo = p.id_periodo)))
LEFT JOIN ( SELECT documento.id_periodo, count(*) AS total
            FROM documento
            GROUP BY documento.id_periodo) doc ON ((doc.id_periodo = p.id_periodo)))
ORDER BY p.id_periodo;


-- V05: vw_usuarios_rol_carrera
CREATE OR REPLACE VIEW vw_usuarios_rol_carrera AS
SELECT u.id_usuario, u.nombres, u.correo, r.nombre AS rol, c.nombre AS carrera
FROM usuario u
INNER JOIN rol r ON r.id_rol = u.id_rol
LEFT JOIN carrera c ON c.id_carrera = u.id_carrera;


-- V06: vw_carreras_facultad
CREATE OR REPLACE VIEW vw_carreras_facultad AS
SELECT f.id_facultad, f.nombre AS facultad, COUNT(c.id_carrera) AS total_carreras
FROM facultad f
LEFT JOIN carrera c ON c.id_facultad = f.id_facultad
GROUP BY f.id_facultad, f.nombre;


-- V07: vw_usuarios_por_rol
CREATE OR REPLACE VIEW vw_usuarios_por_rol AS
SELECT r.id_rol, r.nombre AS rol, COUNT(u.id_usuario) AS total_usuarios
FROM rol r
LEFT JOIN usuario u ON u.id_rol = r.id_rol
GROUP BY r.id_rol, r.nombre;


-- V08: vw_documentos_detalle
CREATE OR REPLACE VIEW vw_documentos_detalle AS
SELECT d.id_documento, d.titulo, d.nombre_archivo, u.nombres AS tutor, c.nombre AS categoria,
       p.nombre AS periodo, ca.nombre AS carrera, d.fecha_subida, d.anulado
FROM ((((documento d
JOIN usuario u USING (id_usuario))
JOIN categoria_documental c USING (id_categoria))
JOIN periodo p USING (id_periodo))
JOIN carrera ca ON ((ca.id_carrera = d.id_carrera)));


-- V09: vw_documentos_carrera_periodo
CREATE OR REPLACE VIEW vw_documentos_carrera_periodo AS
SELECT ca.nombre AS carrera, p.nombre AS periodo, count(*) AS total_documentos
FROM ((documento d
JOIN carrera ca USING (id_carrera))
JOIN periodo p USING (id_periodo))
WHERE (NOT d.anulado)
GROUP BY ca.id_carrera, ca.nombre, p.id_periodo, p.nombre;


-- V10: vw_ranking_tutores
CREATE OR REPLACE VIEW vw_ranking_tutores AS
SELECT rank() OVER (ORDER BY (count(d.id_documento)) DESC) AS puesto,
       u.nombres AS tutor,
       count(d.id_documento) AS total_documentos
FROM ((usuario u
JOIN rol r USING (id_rol))
LEFT JOIN documento d ON (((d.id_usuario = u.id_usuario) AND (NOT d.anulado))))
WHERE ((r.nombre)::text = 'tutor'::text)
GROUP BY u.id_usuario, u.nombres
ORDER BY (rank() OVER (ORDER BY (count(d.id_documento)) DESC)), u.nombres;
