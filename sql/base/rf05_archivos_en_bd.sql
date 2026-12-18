-- rf05_archivos_en_bd.sql: guarda el contenido de los archivos dentro de la base
-- (repositorio propio). Así los archivos no se pierden cuando Render reinicia o
-- vuelve a desplegar la aplicación.
-- Ejecutar DESPUES de rf04_tutorias.sql. Se puede ejecutar varias veces.

-- Contenido de cada documento. Va en una tabla aparte para que las consultas
-- de la lista de documentos no carguen los bytes.
CREATE TABLE IF NOT EXISTS documento_contenido (
  id_documento integer PRIMARY KEY REFERENCES documento(id_documento) ON DELETE CASCADE,
  contenido    bytea   NOT NULL,
  CONSTRAINT ck_documento_contenido_tamano CHECK (octet_length(contenido) BETWEEN 1 AND 10485760)
);

-- Contenido de cada formato (tabla pequeña: va en la misma fila)
ALTER TABLE formato ADD COLUMN IF NOT EXISTS contenido bytea;

-- Vista de apoyo: entregas por carpeta (cuántos tutores subieron en cada carpeta)
CREATE OR REPLACE VIEW vw_entregas_carpeta AS
SELECT pc.id                           AS id_carpeta,
       pc.id_periodo,
       c.nombre                        AS carpeta,
       COUNT(DISTINCT a.id)            AS cursos_asignados,
       COUNT(DISTINCT d.asignacion_id) AS cursos_entregados
FROM periodo_categoria pc
JOIN categoria_documental c ON c.id_categoria = pc.id_categoria
LEFT JOIN asignacion_tutoria a ON a.id_periodo = pc.id_periodo
LEFT JOIN documento d ON d.periodo_categoria_id = pc.id AND d.asignacion_id = a.id AND NOT d.anulado
GROUP BY pc.id, pc.id_periodo, c.nombre;
