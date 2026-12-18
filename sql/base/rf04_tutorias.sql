-- rf04_tutorias.sql: tablas para las pantallas del prototipo de Figma
--   * Carpetas por periodo (activar / desactivar)      -> periodo_categoria.activa
--   * Asignaciones de tutoría (tutor, carrera, semestre, paralelo)
--   * Formatos en Word que descargan los tutores
-- Ejecutar DESPUES de rf01.sql, rf02.sql y rf03.sql (incluye lo de rf03b_documentos.sql).
-- Se puede ejecutar varias veces sin error.

-- ---------- Carpetas (categorías habilitadas en un periodo) ----------
-- Cada fila de periodo_categoria es una "carpeta". Se le agrega un id propio
-- (lo usa documento.periodo_categoria_id) y una bandera para ocultarla a los tutores.
ALTER TABLE periodo_categoria
  ADD COLUMN IF NOT EXISTS id     integer GENERATED ALWAYS AS IDENTITY,
  ADD COLUMN IF NOT EXISTS activa boolean NOT NULL DEFAULT true;

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'uq_periodo_categoria_id') THEN
    ALTER TABLE periodo_categoria ADD CONSTRAINT uq_periodo_categoria_id UNIQUE (id);
  END IF;
END $$;

-- ---------- Asignaciones de tutoría ----------
-- Un tutor puede tener varios cursos (carrera + semestre + paralelo) en un periodo.
CREATE TABLE IF NOT EXISTS asignacion_tutoria (
  id          integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_usuario  integer  NOT NULL REFERENCES usuario(id_usuario) ON DELETE RESTRICT,
  id_periodo  integer  NOT NULL REFERENCES periodo(id_periodo) ON DELETE RESTRICT,
  id_carrera  integer  NOT NULL REFERENCES carrera(id_carrera) ON DELETE RESTRICT,
  semestre    smallint NOT NULL,
  paralelo    varchar(2) NOT NULL,
  CONSTRAINT ck_asignacion_semestre CHECK (semestre BETWEEN 1 AND 10),
  CONSTRAINT ck_asignacion_paralelo CHECK (paralelo ~ '^[A-Z]{1,2}$'),
  CONSTRAINT uq_asignacion UNIQUE (id_usuario, id_periodo, id_carrera, semestre, paralelo)
);
CREATE INDEX IF NOT EXISTS ix_asignacion_periodo_carrera
  ON asignacion_tutoria (id_periodo, id_carrera, semestre, paralelo);
CREATE INDEX IF NOT EXISTS ix_asignacion_usuario
  ON asignacion_tutoria (id_usuario, id_periodo);

-- ---------- Formatos (plantillas en Word) ----------
CREATE TABLE IF NOT EXISTS formato (
  id             integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nombre         varchar(150) NOT NULL,
  nombre_archivo varchar(255) NOT NULL,
  ruta_archivo   varchar(500) NOT NULL,
  tipo_archivo   varchar(10)  NOT NULL,
  tamano_bytes   integer      NOT NULL,
  fecha_subida   timestamp    NOT NULL DEFAULT now(),
  activo         boolean      NOT NULL DEFAULT true,
  CONSTRAINT ck_formato_nombre CHECK (length(trim(nombre)) > 0),
  CONSTRAINT ck_formato_tipo   CHECK (tipo_archivo IN ('DOCX', 'DOC', 'PDF', 'XLSX')),
  CONSTRAINT ck_formato_tamano CHECK (tamano_bytes > 0 AND tamano_bytes <= 10485760)
);

-- ---------- Columnas y llaves de documento (lo mismo de rf03b, por si no se ejecutó) ----------
ALTER TABLE documento
  ADD COLUMN IF NOT EXISTS asignacion_id        integer,
  ADD COLUMN IF NOT EXISTS periodo_categoria_id integer,
  ADD COLUMN IF NOT EXISTS ruta_storage         varchar(500);
CREATE INDEX IF NOT EXISTS idx_documento_asignacion_carpeta
  ON documento (asignacion_id, periodo_categoria_id);

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_documento_asignacion') THEN
    ALTER TABLE documento ADD CONSTRAINT fk_documento_asignacion
      FOREIGN KEY (asignacion_id) REFERENCES asignacion_tutoria(id) ON DELETE RESTRICT;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_documento_carpeta') THEN
    ALTER TABLE documento ADD CONSTRAINT fk_documento_carpeta
      FOREIGN KEY (periodo_categoria_id) REFERENCES periodo_categoria(id) ON DELETE RESTRICT;
  END IF;
END $$;
