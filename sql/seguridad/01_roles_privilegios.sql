/* 01_roles_privilegios.sql
 * Roles, usuarios de prueba y privilegios de PostgreSQL - Repositorio de Tutorias
 * Grupo 07 - Administracion de Bases de Datos (UTEQ)
 *
 * Ejecutar AL FINAL, con el dueno de la base, despues de sql/base y sql/elementos.
 * Se puede ejecutar varias veces: primero quita los permisos y luego da solo los necesarios.
 *
 * Roles de grupo (NOLOGIN: no inician sesion, solo agrupan permisos)
 *   rol_administrador  gestiona catalogos, periodos, usuarios y documentos (perfil administrativo)
 *   rol_coordinador    solo lectura para el seguimiento (coordinador de carrera y de area)
 *   rol_tutor          consulta sus carpetas, sube documentos y los anula
 *   rol_auditor        solo lectura del historial y de los reportes
 *   rol_aplicacion     rol tecnico de la conexion de la app (ASP.NET Core)
 *
 * Usuarios (LOGIN): usr_admin_prueba, usr_coordinador_prueba, usr_tutor_prueba,
 *                   usr_auditor_prueba y usr_app.
 * Se crean SIN contrasena, por eso no pueden entrar hasta que se les asigne una (paso 10).
 */

-- ============================================================
-- 1. Roles de grupo
-- ============================================================
DO $$
DECLARE
    v_rol text;
BEGIN
    FOREACH v_rol IN ARRAY ARRAY['rol_administrador', 'rol_coordinador', 'rol_tutor', 'rol_auditor', 'rol_aplicacion'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_rol) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE', v_rol);
        END IF;
    END LOOP;
END $$;

COMMENT ON ROLE rol_administrador IS 'Gestiona catalogos, periodos, usuarios y documentos. Sin DDL ni acceso al historial.';
COMMENT ON ROLE rol_coordinador   IS 'Solo lectura para el seguimiento de entregas.';
COMMENT ON ROLE rol_tutor         IS 'Consulta carpetas, sube documentos y los anula.';
COMMENT ON ROLE rol_auditor       IS 'Solo lectura del historial y de los reportes.';
COMMENT ON ROLE rol_aplicacion    IS 'Rol tecnico: solo las operaciones que hace el codigo de la app.';

-- ============================================================
-- 2. Usuarios (LOGIN) y asignacion a su rol
-- ============================================================
DO $$
DECLARE
    v_usuario text;
BEGIN
    FOREACH v_usuario IN ARRAY ARRAY['usr_admin_prueba', 'usr_coordinador_prueba', 'usr_tutor_prueba', 'usr_auditor_prueba', 'usr_app'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_usuario) THEN
            EXECUTE format('CREATE ROLE %I LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE', v_usuario);
        END IF;
    END LOOP;
END $$;

GRANT rol_administrador TO usr_admin_prueba;
GRANT rol_coordinador   TO usr_coordinador_prueba;
GRANT rol_tutor         TO usr_tutor_prueba;
GRANT rol_auditor       TO usr_auditor_prueba;
GRANT rol_aplicacion    TO usr_app;

-- ============================================================
-- 3. Quitar permisos generales (minimo privilegio)
-- ============================================================
-- Los roles empiezan sin nada: la matriz queda exactamente como esta escrita abajo
REVOKE ALL ON ALL TABLES    IN SCHEMA public FROM PUBLIC, rol_administrador, rol_coordinador, rol_tutor, rol_auditor, rol_aplicacion;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM PUBLIC, rol_administrador, rol_coordinador, rol_tutor, rol_auditor, rol_aplicacion;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

DO $$
DECLARE
    v_rutina  regprocedure;
    v_externo text;
BEGIN
    -- PostgreSQL deja ejecutar toda funcion nueva a cualquiera (PUBLIC). Se quita en las
    -- rutinas del proyecto; las de extensiones (crypt, gen_salt) no se tocan.
    FOR v_rutina IN
        SELECT p.oid::regprocedure
        FROM pg_proc p
        WHERE p.pronamespace = 'public'::regnamespace
          AND NOT EXISTS (SELECT 1 FROM pg_depend d
                          WHERE d.classid = 'pg_proc'::regclass AND d.objid = p.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('REVOKE ALL ON ROUTINE %s FROM PUBLIC, rol_administrador, rol_coordinador, rol_tutor, rol_auditor, rol_aplicacion', v_rutina);
        -- Supabase tiene roles para su API web (anon, authenticated). La app no usa esa API.
        FOR v_externo IN SELECT rolname FROM pg_roles WHERE rolname IN ('anon', 'authenticated') LOOP
            EXECUTE format('REVOKE ALL ON ROUTINE %s FROM %I', v_rutina, v_externo);
        END LOOP;
    END LOOP;

    FOR v_externo IN SELECT rolname FROM pg_roles WHERE rolname IN ('anon', 'authenticated') LOOP
        EXECUTE format('REVOKE ALL ON ALL TABLES IN SCHEMA public FROM %I', v_externo);
        EXECUTE format('REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM %I', v_externo);
    END LOOP;

    -- Conexion: en la base local solo entran los roles del proyecto (y el dueno).
    -- En Supabase no se quita CONNECT a PUBLIC porque lo usan sus servicios internos.
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
        EXECUTE format('REVOKE ALL ON DATABASE %I FROM PUBLIC', current_database());
    END IF;
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO rol_administrador, rol_coordinador, rol_tutor, rol_auditor, rol_aplicacion', current_database());
END $$;

GRANT USAGE ON SCHEMA public TO rol_administrador, rol_coordinador, rol_tutor, rol_auditor, rol_aplicacion;

-- ============================================================
-- 4. Auditoria protegida: la escriben los disparadores, no los usuarios
-- ============================================================
-- Con SECURITY DEFINER el disparador escribe con los permisos del dueno. Asi nadie necesita
-- INSERT en las tablas de auditoria. T03 (periodo) ya estaba asi; faltaban T06 y T10.
ALTER FUNCTION public.trgfn_auditoria_usuario() SECURITY DEFINER SET search_path = public, pg_temp;
ALTER FUNCTION public.trg_auditoria_documento() SECURITY DEFINER SET search_path = public, pg_temp;
-- Dentro de un SECURITY DEFINER current_user es el dueno; session_user es quien se conecto
ALTER TABLE public.auditoria_periodo   ALTER COLUMN usuario_bd SET DEFAULT session_user;
ALTER TABLE public.auditoria_documento ALTER COLUMN usuario_bd SET DEFAULT session_user;

-- ============================================================
-- 5. rol_administrador
-- ============================================================
GRANT SELECT ON rol TO rol_administrador;
GRANT SELECT, INSERT, UPDATE, DELETE ON facultad, carrera, periodo, categoria_documental, periodo_categoria TO rol_administrador;
-- usuario: administra las cuentas, pero no puede leer el hash de la contrasena
GRANT SELECT (id_usuario, nombres, correo, id_rol, id_carrera) ON usuario TO rol_administrador;
GRANT INSERT, UPDATE, DELETE ON usuario TO rol_administrador;
GRANT SELECT, INSERT, DELETE ON asignacion_tutoria TO rol_administrador;
-- documento y formato: sin DELETE, se anulan o se desactivan para no perder el historial
GRANT SELECT, INSERT, UPDATE ON documento, formato TO rol_administrador;
GRANT SELECT, INSERT ON documento_contenido TO rol_administrador;
GRANT SELECT, INSERT, DELETE ON resumen_periodo TO rol_administrador;   -- los usa sp_resumen_periodo
GRANT SELECT ON vw_periodos_estado, vw_categorias_por_periodo, vw_categorias_sin_uso, vw_resumen_periodos,
                vw_usuarios_rol_carrera, vw_carreras_facultad, vw_usuarios_por_rol, vw_documentos_detalle,
                vw_documentos_carrera_periodo, vw_ranking_tutores, vw_entregas_carpeta TO rol_administrador;
GRANT USAGE ON SEQUENCE documento_id_documento_seq TO rol_administrador;
GRANT EXECUTE ON FUNCTION fn_periodo_activo(), fn_estado_periodo(integer), fn_contar_carreras_facultad(integer),
                          fn_validar_correo(text), fn_validar_extension(text),
                          fn_porcentaje_cumplimiento(integer, integer) TO rol_administrador;
GRANT EXECUTE ON PROCEDURE sp_crear_periodo(varchar, date, date), sp_cerrar_periodo(integer),
                           sp_reutilizar_categorias(integer, integer), sp_registrar_facultad(text),
                           sp_registrar_carrera(integer, text), sp_registrar_usuario(text, text, integer, integer),
                           sp_cambiar_rol_usuario(integer, integer), sp_anular_documento(integer, text),
                           sp_resumen_periodo(integer) TO rol_administrador;

-- ============================================================
-- 6. rol_coordinador (solo lectura)
-- ============================================================
GRANT SELECT ON carrera, periodo, categoria_documental, periodo_categoria, asignacion_tutoria,
                documento, documento_contenido, formato TO rol_coordinador;
GRANT SELECT (id_usuario, nombres, id_carrera) ON usuario TO rol_coordinador;   -- sin correo ni contrasena
GRANT SELECT ON vw_entregas_carpeta, vw_documentos_detalle, vw_documentos_carrera_periodo TO rol_coordinador;

-- ============================================================
-- 7. rol_tutor
-- ============================================================
GRANT SELECT ON carrera, periodo, categoria_documental, periodo_categoria, asignacion_tutoria, formato TO rol_tutor;
GRANT SELECT (id_usuario, nombres, id_carrera) ON usuario TO rol_tutor;         -- sin correo ni contrasena
GRANT SELECT, INSERT ON documento, documento_contenido TO rol_tutor;
-- Solo las columnas que cambia sp_anular_documento: no puede editar titulo, periodo ni autor
GRANT UPDATE (anulado, motivo_anulacion, fecha_anulacion) ON documento TO rol_tutor;
GRANT USAGE ON SEQUENCE documento_id_documento_seq TO rol_tutor;
GRANT EXECUTE ON FUNCTION fn_validar_extension(text) TO rol_tutor;              -- la llama el disparador T08
GRANT EXECUTE ON PROCEDURE sp_anular_documento(integer, text) TO rol_tutor;

-- ============================================================
-- 8. rol_auditor (solo lectura del historial y los reportes)
-- ============================================================
GRANT SELECT ON auditoria_periodo, auditoria_usuario, auditoria_documento, resumen_periodo TO rol_auditor;
GRANT SELECT ON rol, facultad, carrera, periodo, categoria_documental, periodo_categoria,
                asignacion_tutoria, documento TO rol_auditor;
GRANT SELECT (id_usuario, nombres, id_rol, id_carrera) ON usuario TO rol_auditor;
GRANT SELECT ON vw_periodos_estado, vw_categorias_por_periodo, vw_categorias_sin_uso, vw_resumen_periodos,
                vw_carreras_facultad, vw_usuarios_por_rol, vw_documentos_detalle,
                vw_documentos_carrera_periodo, vw_ranking_tutores, vw_entregas_carpeta TO rol_auditor;
GRANT EXECUTE ON FUNCTION fn_periodo_activo(), fn_total_categorias_periodo(integer), fn_estado_periodo(integer),
                          fn_total_documentos_tutor(integer), fn_porcentaje_cumplimiento(integer, integer),
                          cur_categorias_por_periodo(), cur_categorias_sin_uso(), cur_usuarios_por_rol(),
                          cur_usuarios_por_carrera(), cur_usuarios_sin_carrera(), cur_documentos_por_categoria(integer),
                          cur_categorias_sin_documentos(integer), cur_documentos_duplicados(),
                          cur_reporte_por_tutor() TO rol_auditor;

-- ============================================================
-- 9. rol_aplicacion (lo que ejecuta el codigo de app/, nada mas)
-- ============================================================
GRANT SELECT ON rol TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE, DELETE ON facultad, carrera, usuario, periodo, categoria_documental, periodo_categoria TO rol_aplicacion;
GRANT SELECT, INSERT, DELETE ON asignacion_tutoria TO rol_aplicacion;
GRANT SELECT, INSERT, UPDATE ON documento, formato, recuperacion_contrasena TO rol_aplicacion;
GRANT SELECT, INSERT ON documento_contenido TO rol_aplicacion;
GRANT SELECT ON vw_entregas_carpeta TO rol_aplicacion;
GRANT USAGE ON SEQUENCE documento_id_documento_seq TO rol_aplicacion;
GRANT EXECUTE ON FUNCTION fn_periodo_activo(), fn_contar_carreras_facultad(integer),
                          fn_validar_correo(text), fn_validar_extension(text) TO rol_aplicacion;
GRANT EXECUTE ON PROCEDURE sp_anular_documento(integer, text) TO rol_aplicacion;

-- ============================================================
-- 10. Contrasenas: se escriben a mano, NUNCA se guardan en este archivo ni en GitHub
-- ============================================================
-- En psql:    \password usr_tutor_prueba      (la pide sin mostrarla)
-- En pgAdmin: Login/Group Roles > usuario > Properties > Definition > Password

-- ============================================================
-- 11. Consulta de control: roles, usuarios y a que grupo pertenece cada uno
-- ============================================================
SELECT r.rolname AS rol, r.rolcanlogin AS inicia_sesion, r.rolsuper AS superusuario,
       r.rolcreatedb AS crea_bases, r.rolcreaterole AS crea_roles,
       COALESCE(string_agg(g.rolname, ', '), '-') AS miembro_de
FROM pg_roles r
LEFT JOIN pg_auth_members m ON m.member = r.oid
LEFT JOIN pg_roles g ON g.oid = m.roleid
WHERE r.rolname LIKE 'rol\_%' OR r.rolname LIKE 'usr\_%\_prueba' OR r.rolname = 'usr_app'
GROUP BY r.rolname, r.rolcanlogin, r.rolsuper, r.rolcreatedb, r.rolcreaterole
ORDER BY r.rolcanlogin, r.rolname;
