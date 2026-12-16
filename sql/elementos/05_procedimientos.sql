-- 05_procedimientos.sql
-- Procedimientos almacenados P04 a P10 - Repositorio de Tutorias
-- Grupo 07 - Administracion de Bases de Datos (UTEQ)
--
-- Nota: P01-P03 (Roselyn, modulo Periodos/Categorias) no se encontraron en el
-- repositorio/ramas al momento de ordenar los scripts. Deben agregarse aqui
-- cuando esten disponibles. Los procedimientos P04-P10 si estan incluidos.
--
-- Ejecutar despues de: sql/base/00_base.sql, rf01.sql, rf02.sql, rf03.sql
-- y de sql/elementos/01_funciones.sql a 04_vistas.sql.

-- ============================================================
-- P04 (Kamila): sp_registrar_facultad
-- Registra una facultad nueva si el nombre no existe.
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_registrar_facultad(p_nombre text)
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM facultad WHERE nombre = p_nombre) THEN
        RAISE EXCEPTION 'La facultad ya existe';
    END IF;

    INSERT INTO facultad (nombre) VALUES (p_nombre);
END;
$$;

-- ============================================================
-- P05 (Kamila): sp_registrar_carrera
-- Registra una carrera dentro de una facultad que exista.
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_registrar_carrera(p_id_facultad integer, p_nombre text)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM facultad WHERE id_facultad = p_id_facultad) THEN
        RAISE EXCEPTION 'La facultad no existe';
    END IF;

    INSERT INTO carrera (id_facultad, nombre) VALUES (p_id_facultad, p_nombre);
END;
$$;

-- ============================================================
-- P06 (Kamila): sp_registrar_usuario
-- Registra un usuario con su rol y carrera. Valida correo, rol
-- y regla de carrera segun el rol.
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_registrar_usuario(
    p_nombres text,
    p_correo text,
    p_id_rol integer,
    p_id_carrera integer
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT fn_validar_correo(p_correo) THEN
        RAISE EXCEPTION 'Correo no valido';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM rol WHERE id_rol = p_id_rol) THEN
        RAISE EXCEPTION 'El rol no existe';
    END IF;

    IF p_id_rol IN (2, 4) AND p_id_carrera IS NULL THEN
        RAISE EXCEPTION 'Este rol necesita carrera';
    END IF;

    IF p_id_rol IN (1, 3) AND p_id_carrera IS NOT NULL THEN
        RAISE EXCEPTION 'Este rol no debe tener carrera';
    END IF;

    INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
    VALUES (p_nombres, p_correo, p_id_rol, p_id_carrera);
END;
$$;

-- ============================================================
-- P07 (Kamila): sp_cambiar_rol_usuario
-- Cambia el rol de un usuario. trg_auditoria_usuario registra
-- el cambio en historial_usuario.
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_cambiar_rol_usuario(p_id_usuario integer, p_id_rol integer)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM usuario WHERE id_usuario = p_id_usuario) THEN
        RAISE EXCEPTION 'El usuario no existe';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM rol WHERE id_rol = p_id_rol) THEN
        RAISE EXCEPTION 'El rol no existe';
    END IF;

    UPDATE usuario
    SET id_rol = p_id_rol
    WHERE id_usuario = p_id_usuario;
END;
$$;

-- ============================================================
-- P08 (Mayummy): sp_subir_documento
-- Registra un documento validando periodo activo, pertenencia
-- de categoria al periodo y extension permitida.
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_subir_documento(
  p_titulo text, p_archivo text, p_tamano int,
  p_usuario int, p_periodo int, p_categoria int, p_carrera int)
LANGUAGE plpgsql
AS $$
DECLARE
  v_tipo text;
BEGIN
  -- El periodo debe existir y estar activo
  IF NOT EXISTS (SELECT 1 FROM periodo
                 WHERE id_periodo = p_periodo AND estado = 'ACTIVO') THEN
    RAISE EXCEPTION 'El periodo no existe o no esta activo';
  END IF;

  -- La categoria debe pertenecer al periodo
  IF NOT EXISTS (SELECT 1 FROM periodo_categoria
                 WHERE id_periodo = p_periodo AND id_categoria = p_categoria) THEN
    RAISE EXCEPTION 'La categoria no pertenece al periodo';
  END IF;

  -- La extension debe ser permitida
  IF NOT fn_validar_extension(p_archivo) THEN
    RAISE EXCEPTION 'Extension no permitida: %', p_archivo;
  END IF;

  -- Se define el tipo segun el final del nombre
  IF lower(right(p_archivo, 5)) = '.docx' THEN
    v_tipo := 'DOCX';
  ELSE
    v_tipo := 'PDF';
  END IF;

  INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
                         tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
  VALUES (p_titulo, p_archivo, 'uploads/' || p_archivo, v_tipo,
          p_tamano, p_usuario, p_periodo, p_categoria, p_carrera);
END;
$$;

-- ============================================================
-- P09 (Mayummy): sp_anular_documento
-- Anula un documento (no lo borra) dejando motivo y fecha.
-- Requiere columnas anulado/motivo_anulacion/fecha_anulacion.
-- ============================================================
CREATE OR REPLACE PROCEDURE sp_anular_documento(p_documento int, p_motivo text)
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM documento
                 WHERE id_documento = p_documento AND NOT anulado) THEN
    RAISE EXCEPTION 'El documento no existe o ya esta anulado';
  END IF;

  UPDATE documento
  SET anulado = true,
      motivo_anulacion = p_motivo,
      fecha_anulacion = now()
  WHERE id_documento = p_documento;
END;
$$;

-- ============================================================
-- P10 (Mayummy): sp_resumen_periodo
-- Genera el resumen de documentos por carrera y categoria
-- para un periodo. Requiere la tabla resumen_periodo.
-- ============================================================
CREATE TABLE IF NOT EXISTS resumen_periodo (
  id_periodo int,
  carrera text,
  categoria text,
  total_documentos bigint,
  cumplimiento numeric,
  generado timestamp DEFAULT now()
);

CREATE OR REPLACE PROCEDURE sp_resumen_periodo(p_periodo int)
LANGUAGE plpgsql
AS $$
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
$$;
