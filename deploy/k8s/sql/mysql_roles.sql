INSTALL COMPONENT 'file://component_validate_password';
SET PERSIST validate_password.policy = 'MEDIUM';
SET PERSIST validate_password.length = 15;
SET PERSIST validate_password.mixed_case_count = 1;
SET PERSIST validate_password.number_count = 1;
SET PERSIST validate_password.special_char_count = 1;

CREATE DATABASE IF NOT EXISTS campus;

CREATE TABLE IF NOT EXISTS campus.items (
    id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    station VARCHAR(120) NOT NULL,
    status VARCHAR(32) NOT NULL,
    created_at DATETIME NOT NULL,
    attachment_key VARCHAR(300),
    attachment_name VARCHAR(200),
    attachment_type VARCHAR(100)
);
