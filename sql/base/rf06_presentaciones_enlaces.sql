-- rf06_presentaciones_enlaces.sql
-- Permite subir presentaciones de PowerPoint y enlaces (por ejemplo Genially)
-- en documentos y formatos. Se puede ejecutar varias veces.
-- Orden: después de rf05 y de sql/elementos (vuelve a definir F09 y T08).

-- ---------- documento ----------
ALTER TABLE documento ADD COLUMN IF NOT EXISTS url_enlace varchar(500);

ALTER TABLE documento DROP CONSTRAINT IF EXISTS ck_documento_tipo;
ALTER TABLE documento ADD CONSTRAINT ck_documento_tipo
    CHECK (tipo_archivo IN ('PDF', 'DOCX', 'DOC', 'PPTX', 'PPT', 'ENLACE'));

-- Un enlace no tiene tamaño; un archivo pesa entre 1 byte y 10 MB
ALTER TABLE documento DROP CONSTRAINT IF EXISTS ck_documento_tamano;
ALTER TABLE documento ADD CONSTRAINT ck_documento_tamano
    CHECK ((tipo_archivo = 'ENLACE' AND tamano_bytes = 0)
        OR (tipo_archivo <> 'ENLACE' AND tamano_bytes > 0 AND tamano_bytes <= 10485760));

-- Si es enlace debe tener una dirección http(s); si es archivo no lleva enlace
ALTER TABLE documento DROP CONSTRAINT IF EXISTS ck_documento_enlace;
ALTER TABLE documento ADD CONSTRAINT ck_documento_enlace
    CHECK ((tipo_archivo = 'ENLACE' AND url_enlace ~* '^https?://[^\s]+$')
        OR (tipo_archivo <> 'ENLACE' AND url_enlace IS NULL));

-- ---------- formato ----------
ALTER TABLE formato ADD COLUMN IF NOT EXISTS url_enlace varchar(500);

ALTER TABLE formato DROP CONSTRAINT IF EXISTS ck_formato_tipo;
ALTER TABLE formato ADD CONSTRAINT ck_formato_tipo
    CHECK (tipo_archivo IN ('DOCX', 'DOC', 'PDF', 'XLSX', 'PPTX', 'PPT', 'ENLACE'));

ALTER TABLE formato DROP CONSTRAINT IF EXISTS ck_formato_tamano;
ALTER TABLE formato ADD CONSTRAINT ck_formato_tamano
    CHECK ((tipo_archivo = 'ENLACE' AND tamano_bytes = 0)
        OR (tipo_archivo <> 'ENLACE' AND tamano_bytes > 0 AND tamano_bytes <= 10485760));

ALTER TABLE formato DROP CONSTRAINT IF EXISTS ck_formato_enlace;
ALTER TABLE formato ADD CONSTRAINT ck_formato_enlace
    CHECK ((tipo_archivo = 'ENLACE' AND url_enlace ~* '^https?://[^\s]+$')
        OR (tipo_archivo <> 'ENLACE' AND url_enlace IS NULL));

-- ---------- F09: extensiones permitidas (ahora incluye PowerPoint) ----------
CREATE OR REPLACE FUNCTION public.fn_validar_extension(p_archivo text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
AS $function$
BEGIN
  IF p_archivo IS NULL THEN
    RETURN false;
  END IF;

  -- Word, PDF y PowerPoint
  RETURN LOWER(p_archivo) ~ '\.(pdf|docx|doc|pptx|ppt)$';
END;
$function$;

-- ---------- T08: valida archivo o enlace antes de guardar ----------
CREATE OR REPLACE FUNCTION public.trg_validar_documento()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
  IF NEW.nombre_archivo IS NULL OR TRIM(NEW.nombre_archivo) = '' OR NEW.id_categoria IS NULL THEN
    RAISE EXCEPTION 'El documento necesita nombre de archivo y categoría';
  END IF;

  IF NEW.tipo_archivo = 'ENLACE' THEN
    -- Un enlace debe empezar con http:// o https://
    IF NEW.url_enlace IS NULL OR NEW.url_enlace !~* '^https?://[^\s]+$' THEN
      RAISE EXCEPTION 'El enlace no es válido: debe empezar con http:// o https://';
    END IF;
  ELSIF NOT fn_validar_extension(NEW.nombre_archivo) THEN
    RAISE EXCEPTION 'Extensión no permitida: %', NEW.nombre_archivo;
  END IF;

  RETURN NEW;
END;
$function$;
