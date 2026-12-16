-- Tablas de auditoria usadas por los disparadores T03 (periodo), T06 (usuario) y T10 (documento).
-- Ejecutar ANTES de 01_funciones.sql. Se puede ejecutar varias veces.

CREATE TABLE IF NOT EXISTS public.auditoria_periodo (
    id_auditoria  int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_periodo    int,
    nombre        text,
    fecha_inicio  date,
    fecha_fin     date,
    estado        text,
    operacion     text,
    usuario_bd    text DEFAULT current_user,
    fecha         timestamp DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.auditoria_usuario (
    id_auditoria     int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    accion           text,
    id_usuario       int,
    nombres_anterior text,
    nombres_nuevo    text,
    correo_anterior  text,
    correo_nuevo     text,
    rol_anterior     int,
    rol_nuevo        int,
    usuario_bd       text DEFAULT current_user,
    fecha            timestamp DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.auditoria_documento (
    id_auditoria     int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_documento     int,
    operacion        text,
    datos_anteriores jsonb,
    usuario_bd       text DEFAULT current_user,
    fecha            timestamp DEFAULT now()
);