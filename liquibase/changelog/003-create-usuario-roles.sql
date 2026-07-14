--liquibase formatted sql

--changeset guti:003-create-user-roles
CREATE TABLE user_roles (
    uid INTEGER NOT NULL REFERENCES users(uid) ON DELETE CASCADE,
    role_id INTEGER NOT NULL REFERENCES roles(id) ON DELETE RESTRICT,
    assigned_in TIMESTAMP NOT NULL DEFAULT now(),
    PRIMARY KEY (uid, role_id)
);

--rollback DROP TABLE user_roles;

--changeset guti:003-index-user-roles-role
CREATE INDEX idx_user_roles_role_id ON user_roles(role_id);

--rollback DROP INDEX idx_user_roles_role_id;