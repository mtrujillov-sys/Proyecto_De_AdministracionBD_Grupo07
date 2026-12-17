-- rf03b_documentos.sql: subida de documentos por tutoria y carpeta
-- Ejecutar despues de rf03.sql. Se puede ejecutar varias veces.

ALTER TABLE documento
  ADD COLUMN IF NOT EXISTS asignacion_id        integer,
  ADD COLUMN IF NOT EXISTS periodo_categoria_id integer,
  ADD COLUMN IF NOT EXISTS ruta_storage         varchar(500);

CREATE INDEX IF NOT EXISTS idx_documento_asignacion_carpeta
  ON documento (asignacion_id, periodo_categoria_id);

-- Las llaves foraneas se crean solo si ya existen las tablas de las companeras.
-- Volver a ejecutar este archivo despues de rf01b y rf02b.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns
             WHERE table_schema = 'public' AND table_name = 'asignacion_tutoria'
               AND column_name = 'id')
     AND NOT EXISTS (SELECT 1 FROM pg_constraint
                     WHERE conname = 'fk_documento_asignacion') THEN
    ALTER TABLE documento ADD CONSTRAINT fk_documento_asignacion
      FOREIGN KEY (asignacion_id) REFERENCES asignacion_tutoria(id) ON DELETE RESTRICT;
  END IF;

  IF EXISTS (SELECT 1 FROM information_schema.columns
             WHERE table_schema = 'public' AND table_name = 'periodo_categoria'
               AND column_name = 'id')
     AND NOT EXISTS (SELECT 1 FROM pg_constraint
                     WHERE conname = 'fk_documento_carpeta') THEN
    ALTER TABLE documento ADD CONSTRAINT fk_documento_carpeta
      FOREIGN KEY (periodo_categoria_id) REFERENCES periodo_categoria(id) ON DELETE RESTRICT;
  END IF;
END $$;
