--liquibase formatted sql

--changeset guti:002-create-users
CREATE TABLE users (
    uid SERIAL PRIMARY KEY,
    mail VARCHAR(150) NOT NULL UNIQUE,
    name VARCHAR(30) NOT NULL,
    last_name VARCHAR(30) NOT NULL,
    second_last_name VARCHAR(30),
    password_hash VARCHAR(255) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMP NOT NULL DEFAULT now(),
    updated_at TIMESTAMP NOT NULL DEFAULT now()
);

--rollback DROP TABLE users;
