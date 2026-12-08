-- Least-privilege users for MySQL 8.4 (dv-iassin-zinulla-5483).
-- Run as root. Replace the placeholder passwords with values from your
-- secret manager (never commit real ones).

-- Server-side password policy (min 15 chars + upper/lower/digit/special):
INSTALL COMPONENT 'file://component_validate_password';
SET GLOBAL validate_password.length = 15;
SET GLOBAL validate_password.policy = 'MEDIUM';

CREATE DATABASE IF NOT EXISTS campus;

CREATE USER 'admin'@'%'  IDENTIFIED BY 'CHANGE-ME-admin-Pw1!';
CREATE USER 'app_rw'@'%' IDENTIFIED BY 'CHANGE-ME-rw-Passw0rd!' WITH MAX_USER_CONNECTIONS 50;
CREATE USER 'app_ro'@'%' IDENTIFIED BY 'CHANGE-ME-ro-Passw0rd!' WITH MAX_USER_CONNECTIONS 10;

GRANT ALL PRIVILEGES ON campus.* TO 'admin'@'%';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX ON campus.* TO 'app_rw'@'%';
GRANT SELECT ON campus.* TO 'app_ro'@'%';

FLUSH PRIVILEGES;