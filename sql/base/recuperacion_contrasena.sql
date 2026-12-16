-- Tokens de recuperacion de contrasena (se guarda el hash, nunca el token). Se puede ejecutar varias veces.
CREATE TABLE IF NOT EXISTS recuperacion_contrasena (
    id_recuperacion int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    id_usuario      int NOT NULL REFERENCES usuario(id_usuario) ON DELETE CASCADE,
    token_hash      text NOT NULL,
    expira          timestamp NOT NULL,
    usado           boolean NOT NULL DEFAULT false,
    creado          timestamp NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS ix_recuperacion_token ON recuperacion_contrasena(token_hash);