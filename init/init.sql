CREATE SCHEMA IF NOT EXISTS stg;

CREATE TABLE IF NOT EXISTS stg.todos (
    todo_id INTEGER PRIMARY KEY CHECK (todo_id > 0),
    user_id INTEGER NOT NULL CHECK (user_id > 0),
    title TEXT NOT NULL CHECK (length(btrim(title)) > 0),
    completed BOOLEAN NOT NULL,
    title_length INTEGER NOT NULL CHECK (title_length = char_length(title)),
    loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
