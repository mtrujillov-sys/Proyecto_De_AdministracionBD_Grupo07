CREATE EXTENSION IF NOT EXISTS pgcrypto;
ALTER TABLE usuario ADD COLUMN IF NOT EXISTS contrasena_hash text;
UPDATE usuario SET contrasena_hash = crypt('Cambiar123', gen_salt('bf')) WHERE contrasena_hash IS NULL;
