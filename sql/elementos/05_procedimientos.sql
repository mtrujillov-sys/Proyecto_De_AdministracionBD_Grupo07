-- 05_procedimientos.sql
-- Procedimientos almacenados P01 a P10 - Repositorio de Tutorias
-- Grupo 07 - Administracion de Bases de Datos (UTEQ)
--
-- Fuente: definiciones extraidas de la base de datos (public).
-- Ejecutar despues de: sql/base/00_base.sql, rf01.sql, rf02.sql, rf03.sql
-- y de sql/elementos/01_funciones.sql a 04_vistas.sql.

-- ============================================================
-- P01 (Roselyn): sp_crear_periodo
-- Crea un periodo validando nombre y rango de fechas.
-- Solo puede haber un periodo ACTIVO: si ya hay uno, el nuevo se crea CERRADO
-- (se activa después desde la app, en Administración > Periodos).
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_crear_periodo(IN p_nombre character varying, IN p_inicio date, IN p_fin date)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_id integer;
    v_estado varchar := 'ACTIVO';
BEGIN
    IF p_nombre IS NULL OR btrim(p_nombre) = '' THEN
        RAISE EXCEPTION 'El nombre del periodo es obligatorio';
    END IF;
    IF p_inicio IS NULL OR p_fin IS NULL OR p_fin <= p_inicio THEN
        RAISE EXCEPTION 'Las fechas son obligatorias y la fecha fin debe ser mayor que la fecha inicio';
    END IF;
    IF EXISTS (SELECT 1 FROM public.periodo WHERE lower(nombre) = lower(btrim(p_nombre))) THEN
        RAISE EXCEPTION 'Ya existe un periodo con el nombre %', p_nombre;
    END IF;
    IF EXISTS (SELECT 1 FROM public.periodo WHERE p_inicio <= fecha_fin AND p_fin >= fecha_inicio) THEN
        RAISE EXCEPTION 'Las fechas % a % se cruzan con otro periodo existente', p_inicio, p_fin;
    END IF;

    IF EXISTS (SELECT 1 FROM public.periodo WHERE estado = 'ACTIVO') THEN
        v_estado := 'CERRADO';
    END IF;

    INSERT INTO public.periodo (nombre, fecha_inicio, fecha_fin, estado)
    VALUES (btrim(p_nombre), p_inicio, p_fin, v_estado)
    RETURNING id_periodo INTO v_id;

    RAISE NOTICE 'Periodo % creado con id % (estado %)', p_nombre, v_id, v_estado;
END;
$procedure$;

-- ============================================================
-- P02 (Roselyn): sp_cerrar_periodo
-- Cierra un periodo activo (cambia estado a CERRADO).
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_cerrar_periodo(IN p_periodo integer)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_estado varchar;
BEGIN
    SELECT estado INTO v_estado FROM public.periodo WHERE id_periodo = p_periodo;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'El periodo % no existe', p_periodo;
    END IF;
    IF v_estado = 'CERRADO' THEN
        RAISE EXCEPTION 'El periodo % ya esta cerrado', p_periodo;
    END IF;

    UPDATE public.periodo SET estado = 'CERRADO' WHERE id_periodo = p_periodo;
    RAISE NOTICE 'Periodo % cerrado (la operacion queda en auditoria_periodo)', p_periodo;
END;
$procedure$;

-- ============================================================
-- P03 (Roselyn): sp_reutilizar_categorias
-- Copia categorias activas de un periodo origen a uno destino.
-- El destino puede ser un periodo cerrado que aun no empieza (el siguiente semestre).
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_reutilizar_categorias(IN p_origen integer, IN p_destino integer)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_copiadas integer;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.periodo WHERE id_periodo = p_origen) THEN
        RAISE EXCEPTION 'El periodo origen % no existe', p_origen;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.periodo WHERE id_periodo = p_destino) THEN
        RAISE EXCEPTION 'El periodo destino % no existe', p_destino;
    END IF;
    IF p_origen = p_destino THEN
        RAISE EXCEPTION 'El periodo origen y destino no pueden ser el mismo';
    END IF;
    -- Un periodo cerrado que todavía no empieza se puede preparar (copiarle carpetas);
    -- como solo puede haber un periodo ACTIVO, el siguiente semestre se crea cerrado.
    IF EXISTS (SELECT 1 FROM public.periodo WHERE id_periodo = p_destino AND estado = 'CERRADO'
               AND fecha_inicio <= CURRENT_DATE) THEN
        RAISE EXCEPTION 'El periodo destino % esta cerrado', p_destino;
    END IF;

    INSERT INTO public.periodo_categoria (id_periodo, id_categoria)
    SELECT p_destino, pc.id_categoria
    FROM public.periodo_categoria pc
    JOIN public.categoria_documental c ON c.id_categoria = pc.id_categoria
    WHERE pc.id_periodo = p_origen AND c.activa
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_copiadas = ROW_COUNT;

    RAISE NOTICE 'Categorias copiadas del periodo % al %: %', p_origen, p_destino, v_copiadas;
END;
$procedure$;

-- ============================================================
-- P04 (Kamila): sp_registrar_facultad
-- Registra una facultad nueva si el nombre no existe.
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_registrar_facultad(IN p_nombre text)
 LANGUAGE plpgsql
AS $procedure$
BEGIN
    IF EXISTS (SELECT 1 FROM facultad WHERE nombre = p_nombre) THEN
        RAISE EXCEPTION 'La facultad ya existe';
    END IF;

    INSERT INTO facultad (nombre) VALUES (p_nombre);
END;
$procedure$;

-- ============================================================
-- P05 (Kamila): sp_registrar_carrera
-- Registra una carrera dentro de una facultad que exista.
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_registrar_carrera(IN p_id_facultad integer, IN p_nombre text)
 LANGUAGE plpgsql
AS $procedure$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM facultad WHERE id_facultad = p_id_facultad) THEN
        RAISE EXCEPTION 'La facultad no existe';
    END IF;

    INSERT INTO carrera (id_facultad, nombre) VALUES (p_id_facultad, p_nombre);
END;
$procedure$;

-- ============================================================
-- P06 (Kamila): sp_registrar_usuario
-- Registra un usuario validando correo, rol y regla de carrera.
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_registrar_usuario(IN p_nombres text, IN p_correo text, IN p_id_rol integer, IN p_id_carrera integer)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_rol text;
BEGIN
    IF NOT fn_validar_correo(p_correo) THEN
        RAISE EXCEPTION 'El correo no es valido';
    END IF;

    SELECT nombre INTO v_rol FROM rol WHERE id_rol = p_id_rol;
    IF v_rol IS NULL THEN
        RAISE EXCEPTION 'El rol no existe';
    END IF;

    IF v_rol IN ('coordinador de carrera', 'tutor') AND p_id_carrera IS NULL THEN
        RAISE EXCEPTION 'Este rol necesita una carrera';
    END IF;

    INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
    VALUES (p_nombres, p_correo, p_id_rol, p_id_carrera);
END;
$procedure$;

-- ============================================================
-- P07 (Kamila): sp_cambiar_rol_usuario
-- Cambia el rol de un usuario (la auditoria la hace el trigger).
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_cambiar_rol_usuario(IN p_id_usuario integer, IN p_id_rol integer)
 LANGUAGE plpgsql
AS $procedure$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM rol WHERE id_rol = p_id_rol) THEN
        RAISE EXCEPTION 'El rol no existe';
    END IF;

    UPDATE usuario SET id_rol = p_id_rol WHERE id_usuario = p_id_usuario;
END;
$procedure$;

-- ============================================================
-- P08 (Mayummy): sp_subir_documento
-- Registra un documento validando periodo, tutor/carrera,
-- categoria del periodo y extension permitida.
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_subir_documento(IN p_titulo text, IN p_archivo text, IN p_tamano integer, IN p_usuario integer, IN p_periodo integer, IN p_categoria integer, IN p_carrera integer)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
  v_tipo text; v_ini date; v_fin date; v_rol text; v_carrera_tutor int;
BEGIN
  SELECT fecha_inicio, fecha_fin INTO v_ini, v_fin
  FROM periodo WHERE id_periodo = p_periodo AND estado = 'ACTIVO';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El periodo no existe o no esta activo';
  END IF;
  IF CURRENT_DATE NOT BETWEEN v_ini AND v_fin THEN
    RAISE EXCEPTION 'El periodo no esta vigente: va del % al %', v_ini, v_fin;
  END IF;

  SELECT r.nombre, u.id_carrera INTO v_rol, v_carrera_tutor
  FROM usuario u JOIN rol r ON r.id_rol = u.id_rol WHERE u.id_usuario = p_usuario;
  IF NOT FOUND THEN RAISE EXCEPTION 'El usuario no existe'; END IF;
  IF v_rol <> 'tutor' THEN RAISE EXCEPTION 'Solo un tutor puede subir documentos'; END IF;
  IF v_carrera_tutor IS DISTINCT FROM p_carrera THEN
    RAISE EXCEPTION 'La carrera % no corresponde a la carrera del tutor', p_carrera;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM periodo_categoria
                 WHERE id_periodo = p_periodo AND id_categoria = p_categoria) THEN
    RAISE EXCEPTION 'La categoria no pertenece al periodo';
  END IF;
  IF NOT fn_validar_extension(p_archivo) THEN
    RAISE EXCEPTION 'Extension no permitida: %', p_archivo;
  END IF;

  v_tipo := CASE WHEN LOWER(RIGHT(p_archivo, 5)) = '.docx' THEN 'DOCX' ELSE 'PDF' END;

  INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
                         tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
  VALUES (p_titulo, p_archivo, 'uploads/' || p_archivo, v_tipo,
          p_tamano, p_usuario, p_periodo, p_categoria, p_carrera);
END;
$procedure$;

-- ============================================================
-- P09 (Mayummy): sp_anular_documento
-- Anula un documento (no lo borra) dejando motivo y fecha.
-- ============================================================
CREATE OR REPLACE PROCEDURE public.sp_anular_documento(IN p_documento integer, IN p_motivo text)
 LANGUAGE plpgsql
AS $procedure$
BEGIN
  -- Se marca como anulado, no se borra
  UPDATE documento
  SET anulado = true, motivo_anulacion = p_motivo, fecha_anulacion = now()
  WHERE id_documento = p_documento AND NOT anulado;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'El documento no existe o ya esta anulado';
  END IF;
END;
$procedure$;

-- ============================================================
-- P10 (Mayummy): sp_resumen_periodo
-- Genera el resumen de documentos por carrera/categoria de un periodo.
-- Requiere la tabla resumen_periodo y fn_porcentaje_cumplimiento.
-- ============================================================
CREATE TABLE IF NOT EXISTS resumen_periodo (
  id_periodo int,
  carrera text,
  categoria text,
  total_documentos bigint,
  cumplimiento numeric,
  generado timestamp DEFAULT now()
);

CREATE OR REPLACE PROCEDURE public.sp_resumen_periodo(IN p_periodo integer)
 LANGUAGE plpgsql
AS $procedure$
BEGIN
  -- Se borra el resumen anterior del periodo y se vuelve a generar
  DELETE FROM resumen_periodo WHERE id_periodo = p_periodo;

  INSERT INTO resumen_periodo (id_periodo, carrera, categoria,
                               total_documentos, cumplimiento)
  SELECT p_periodo, ca.nombre, c.nombre, count(*),
         fn_porcentaje_cumplimiento(p_periodo, ca.id_carrera)
  FROM documento d
  JOIN carrera ca USING (id_carrera)
  JOIN categoria_documental c USING (id_categoria)
  WHERE d.id_periodo = p_periodo AND NOT d.anulado
  GROUP BY ca.id_carrera, ca.nombre, c.id_categoria, c.nombre;
END;
$procedure$;