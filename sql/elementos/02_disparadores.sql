-- 02_disparadores.sql
-- 10 disparadores con sus funciones asociadas - Repositorio de Tutorías
-- Grupo 07 - Administración de Bases de Datos (UTEQ)
-- Ejecutar después de 01_funciones.sql

-- T01: valida las fechas del periodo (BEFORE INSERT/UPDATE en periodo)
CREATE OR REPLACE FUNCTION public.trgfn_validar_fechas_periodo()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
    IF NEW.fecha_inicio IS NULL OR NEW.fecha_fin IS NULL THEN
        RAISE EXCEPTION 'El periodo debe tener fecha de inicio y fecha de fin';
    END IF;
    IF NEW.fecha_fin <= NEW.fecha_inicio THEN
        RAISE EXCEPTION 'La fecha fin (%) debe ser mayor que la fecha inicio (%)', NEW.fecha_fin, NEW.fecha_inicio;
    END IF;
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_fechas_periodo ON public.periodo;
CREATE TRIGGER trg_validar_fechas_periodo
BEFORE INSERT OR UPDATE ON public.periodo
FOR EACH ROW EXECUTE FUNCTION trgfn_validar_fechas_periodo();

-- T02: normaliza el nombre de la categoría (BEFORE INSERT/UPDATE en categoria_documental)
CREATE OR REPLACE FUNCTION public.trgfn_normalizar_categoria()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
    v_nombre text;
BEGIN
    -- quita espacios al inicio y al final
    v_nombre := btrim(NEW.nombre);

    -- cambia los espacios dobles por uno solo
    WHILE position('  ' in v_nombre) > 0 LOOP
        v_nombre := replace(v_nombre, '  ', ' ');
    END LOOP;

    -- primera letra en mayuscula
    IF v_nombre <> '' THEN
        v_nombre := upper(left(v_nombre, 1)) || substr(v_nombre, 2);
    END IF;

    NEW.nombre := v_nombre;
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_normalizar_categoria ON public.categoria_documental;
CREATE TRIGGER trg_normalizar_categoria
BEFORE INSERT OR UPDATE ON public.categoria_documental
FOR EACH ROW EXECUTE FUNCTION trgfn_normalizar_categoria();

-- T03: guarda los valores anteriores del periodo (AFTER UPDATE/DELETE en periodo)
CREATE OR REPLACE FUNCTION public.trgfn_auditoria_periodo()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
BEGIN
    INSERT INTO public.auditoria_periodo (id_periodo, nombre, fecha_inicio, fecha_fin, estado, operacion)
    VALUES (OLD.id_periodo, OLD.nombre, OLD.fecha_inicio, OLD.fecha_fin, OLD.estado, TG_OP);
    RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS trg_auditoria_periodo ON public.periodo;
CREATE TRIGGER trg_auditoria_periodo
AFTER UPDATE OR DELETE ON public.periodo
FOR EACH ROW EXECUTE FUNCTION trgfn_auditoria_periodo();

-- T04: valida el correo del usuario (BEFORE INSERT/UPDATE en usuario)
CREATE OR REPLACE FUNCTION public.trgfn_validar_correo_usuario()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
    IF NOT fn_validar_correo(NEW.correo) THEN
        RAISE EXCEPTION 'El correo no es valido';
    END IF;
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_correo_usuario ON public.usuario;
CREATE TRIGGER trg_validar_correo_usuario
BEFORE INSERT OR UPDATE ON public.usuario
FOR EACH ROW EXECUTE FUNCTION trgfn_validar_correo_usuario();

-- T05: no deja eliminar una facultad que tiene carreras (BEFORE DELETE en facultad)
CREATE OR REPLACE FUNCTION public.trgfn_bloquear_eliminar_facultad()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
    IF fn_contar_carreras_facultad(OLD.id_facultad) > 0 THEN
        RAISE EXCEPTION 'No se puede eliminar la facultad porque tiene carreras';
    END IF;
    RETURN OLD;
END;
$function$;

DROP TRIGGER IF EXISTS trg_bloquear_eliminar_facultad ON public.facultad;
CREATE TRIGGER trg_bloquear_eliminar_facultad
BEFORE DELETE ON public.facultad
FOR EACH ROW EXECUTE FUNCTION trgfn_bloquear_eliminar_facultad();

-- T06: registra los cambios de usuario (AFTER INSERT/UPDATE/DELETE en usuario)
CREATE OR REPLACE FUNCTION public.trgfn_auditoria_usuario()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO auditoria_usuario (accion, id_usuario, nombres_nuevo, correo_nuevo, rol_nuevo)
        VALUES ('INSERT', NEW.id_usuario, NEW.nombres, NEW.correo, NEW.id_rol);
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO auditoria_usuario (accion, id_usuario, nombres_anterior, nombres_nuevo,
                                       correo_anterior, correo_nuevo, rol_anterior, rol_nuevo)
        VALUES ('UPDATE', NEW.id_usuario, OLD.nombres, NEW.nombres,
                OLD.correo, NEW.correo, OLD.id_rol, NEW.id_rol);
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO auditoria_usuario (accion, id_usuario, nombres_anterior, correo_anterior, rol_anterior)
        VALUES ('DELETE', OLD.id_usuario, OLD.nombres, OLD.correo, OLD.id_rol);
    END IF;
    RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS trg_auditoria_usuario ON public.usuario;
CREATE TRIGGER trg_auditoria_usuario
AFTER INSERT OR UPDATE OR DELETE ON public.usuario
FOR EACH ROW EXECUTE FUNCTION trgfn_auditoria_usuario();

-- T07: una carrera solo puede tener un coordinador (BEFORE INSERT/UPDATE en usuario)
CREATE OR REPLACE FUNCTION public.trgfn_coordinador_unico_carrera()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
    v_rol_coordinador integer;
BEGIN
    SELECT id_rol INTO v_rol_coordinador
    FROM rol
    WHERE nombre = 'coordinador de carrera';

    IF NEW.id_rol = v_rol_coordinador AND NEW.id_carrera IS NOT NULL THEN
        IF EXISTS (SELECT 1
                   FROM usuario
                   WHERE id_rol = v_rol_coordinador
                   AND id_carrera = NEW.id_carrera
                   AND id_usuario <> COALESCE(NEW.id_usuario, 0)) THEN
            RAISE EXCEPTION 'Esta carrera ya tiene un coordinador de carrera';
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_coordinador_unico_carrera ON public.usuario;
CREATE TRIGGER trg_coordinador_unico_carrera
BEFORE INSERT OR UPDATE ON public.usuario
FOR EACH ROW EXECUTE FUNCTION trgfn_coordinador_unico_carrera();

-- T08: valida el nombre y la extensión del documento (BEFORE INSERT en documento)
CREATE OR REPLACE FUNCTION public.trg_validar_documento()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
  -- El documento necesita nombre de archivo y categoría
  IF NEW.nombre_archivo IS NULL OR TRIM(NEW.nombre_archivo) = '' OR NEW.id_categoria IS NULL THEN
    RAISE EXCEPTION 'El documento necesita nombre de archivo y categoría';
  END IF;

  IF NEW.tipo_archivo = 'ENLACE' THEN
    -- Un enlace (por ejemplo Genially) debe empezar con http:// o https://
    IF NEW.url_enlace IS NULL OR NEW.url_enlace !~* '^https?://[^\s]+$' THEN
      RAISE EXCEPTION 'El enlace no es válido: debe empezar con http:// o https://';
    END IF;
  -- Si es archivo, la extensión debe ser permitida
  ELSIF NOT fn_validar_extension(NEW.nombre_archivo) THEN
    RAISE EXCEPTION 'Extensión no permitida: %', NEW.nombre_archivo;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_documento ON public.documento;
CREATE TRIGGER trg_validar_documento
BEFORE INSERT ON public.documento
FOR EACH ROW EXECUTE FUNCTION trg_validar_documento();

-- T09: no permite subir documentos a un periodo cerrado (BEFORE INSERT en documento)
CREATE OR REPLACE FUNCTION public.trg_bloquear_periodo_cerrado()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
  v_estado text;
BEGIN
  SELECT estado INTO v_estado FROM periodo WHERE id_periodo = NEW.id_periodo;

  -- No se permiten documentos en periodos cerrados
  IF v_estado = 'CERRADO' THEN
    RAISE EXCEPTION 'No se pueden subir documentos a un periodo cerrado';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_bloquear_periodo_cerrado ON public.documento;
CREATE TRIGGER trg_bloquear_periodo_cerrado
BEFORE INSERT ON public.documento
FOR EACH ROW EXECUTE FUNCTION trg_bloquear_periodo_cerrado();

-- T10: guarda cómo estaba el documento antes de cambiarlo (AFTER UPDATE/DELETE en documento)
CREATE OR REPLACE FUNCTION public.trg_auditoria_documento()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
  -- Guarda cómo estaba el documento antes del cambio
  INSERT INTO auditoria_documento (id_documento, operacion, datos_anteriores)
  VALUES (OLD.id_documento, TG_OP, to_jsonb(OLD));

  RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS trg_auditoria_documento ON public.documento;
CREATE TRIGGER trg_auditoria_documento
AFTER UPDATE OR DELETE ON public.documento
FOR EACH ROW EXECUTE FUNCTION trg_auditoria_documento();
