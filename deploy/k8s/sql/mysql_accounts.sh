#!/bin/bash

mysql_password_literal() {
    local password=${1//\'/\'\'}
    printf "'%s'" "$password"
}

MYSQL_PWD="${MYSQL_ROOT_PASSWORD:?}" mysql --protocol=socket --user=root <<SQL
SET SESSION sql_mode = 'NO_BACKSLASH_ESCAPES';
CREATE USER 'admin'@'%' IDENTIFIED BY $(mysql_password_literal "${MYSQL_ADMIN_PASSWORD:?}");
CREATE USER 'app_ro'@'%' IDENTIFIED BY $(mysql_password_literal "${MYSQL_RO_PASSWORD:?}")
    WITH MAX_USER_CONNECTIONS 10;
CREATE USER 'app_rw'@'%' IDENTIFIED BY $(mysql_password_literal "${MYSQL_RW_PASSWORD:?}")
    WITH MAX_USER_CONNECTIONS 50;

GRANT ALL PRIVILEGES ON campus.* TO 'admin'@'%';
GRANT SELECT ON campus.* TO 'app_ro'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE ON campus.* TO 'app_rw'@'%';
SQL
