# Bare Metal Proxy Chain + Apache Guacamole + Tomcat Setup Guide

## Architecture Overview

This setup creates a secure bare metal proxy chain with the following components:

1. **Nginx Reverse Proxy** - SSL termination and load balancing (Port 80/443)
2. **Apache Tomcat 9** - Application server hosting Guacamole (Port 8080)
3. **Apache Guacamole** - Remote desktop gateway web application
4. **guacd Daemon** - Core Guacamole proxy daemon (Port 4822)
5. **MariaDB Database** - User authentication and connection storage (Port 3306)

```
Internet → Nginx (80/443) → Tomcat 9 (8080) → Guacamole → guacd (4822) → Remote Hosts
                ↓
          SSL Termination
```

## Prerequisites

- Debian GNU/Linux 12 (bookworm)
- Java 17 OpenJDK (installed)
- Root or sudo access

## Installation Steps

### 1. Install Dependencies

```bash
# Update system packages
sudo apt update

# Install core dependencies
sudo apt install -y nginx mariadb-server build-essential \
  libcairo2-dev libjpeg62-turbo-dev libpng-dev libtool-bin \
  libossp-uuid-dev libvncserver-dev freerdp2-dev libssh2-1-dev \
  libtelnet-dev libwebsockets-dev libpulse-dev libvorbis-dev \
  libwebp-dev libssl-dev libpango1.0-dev libswscale-dev \
  libavcodec-dev libavutil-dev
```

### 2. Secure MariaDB Installation

```bash
# Secure MariaDB installation (follow prompts)
sudo mysql_secure_installation

# Create Guacamole database and user
sudo mysql -u root -e "
CREATE DATABASE guacamole_db; 
CREATE USER 'guacamole_user'@'localhost' IDENTIFIED BY 'guacamole_pass'; 
GRANT SELECT,INSERT,UPDATE,DELETE ON guacamole_db.* TO 'guacamole_user'@'localhost'; 
FLUSH PRIVILEGES;"
```

### 3. Install Apache Tomcat 9

```bash
# Download and install Tomcat 9
cd /home/ichigo/workspace_code
wget https://archive.apache.org/dist/tomcat/tomcat-9/v9.0.96/bin/apache-tomcat-9.0.96.tar.gz

# Create Tomcat user and directories
sudo useradd -m -U -d /opt/tomcat -s /bin/false tomcat
sudo mkdir -p /opt/tomcat
sudo tar -xzf apache-tomcat-9.0.96.tar.gz -C /opt/tomcat --strip-components=1
sudo chown -R tomcat:tomcat /opt/tomcat
```

#### Create Tomcat Systemd Service

```bash
# Create systemd service file
sudo tee /etc/systemd/system/tomcat.service > /dev/null << 'EOF'
[Unit]
Description=Apache Tomcat 9
After=network.target

[Service]
Type=forking
User=tomcat
Group=tomcat

Environment="JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64"
Environment="CATALINA_HOME=/opt/tomcat"
Environment="CATALINA_BASE=/opt/tomcat"
Environment="CATALINA_OPTS=-Xms512M -Xmx1024M -server -XX:+UseParallelGC"
Environment="GUACAMOLE_HOME=/etc/guacamole"

ExecStart=/opt/tomcat/bin/startup.sh
ExecStop=/opt/tomcat/bin/shutdown.sh

Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Enable and start Tomcat
sudo systemctl daemon-reload
sudo systemctl enable tomcat
sudo systemctl start tomcat
```

### 4. Build and Install Apache Guacamole Server

```bash
# Download and build Guacamole server (guacd)
wget https://archive.apache.org/dist/guacamole/1.5.5/source/guacamole-server-1.5.5.tar.gz
tar -xzf guacamole-server-1.5.5.tar.gz
cd guacamole-server-1.5.5

# Configure, build, and install
./configure --with-init-dir=/etc/init.d
make -j$(nproc)
sudo make install
sudo ldconfig
```

#### Create guacd Systemd Service

```bash
# Create guacd systemd service
sudo tee /etc/systemd/system/guacd.service > /dev/null << 'EOF'
[Unit]
Description=Guacamole proxy daemon
Documentation=man:guacd(8)
After=network.target
AssertPathExists=/usr/local/sbin/guacd

[Service]
Type=forking
ExecStart=/usr/local/sbin/guacd
Restart=on-failure
RestartSec=3
User=daemon
Group=daemon

[Install]
WantedBy=multi-user.target
EOF

# Enable and start guacd
sudo systemctl daemon-reload
sudo systemctl enable guacd
sudo systemctl start guacd
```

### 5. Install and Configure Guacamole Client

```bash
# Download Guacamole client and database extension
cd /home/ichigo/workspace_code
wget https://archive.apache.org/dist/guacamole/1.5.5/binary/guacamole-1.5.5.war
wget https://archive.apache.org/dist/guacamole/1.5.5/binary/guacamole-auth-jdbc-1.5.5.tar.gz
tar -xzf guacamole-auth-jdbc-1.5.5.tar.gz

# Download MySQL Connector
wget https://dev.mysql.com/get/Downloads/Connector-J/mysql-connector-j-8.0.33.tar.gz
tar -xzf mysql-connector-j-8.0.33.tar.gz

# Create Guacamole configuration directories
sudo mkdir -p /etc/guacamole/{extensions,lib}

# Deploy components
sudo cp guacamole-1.5.5.war /opt/tomcat/webapps/guacamole.war
sudo cp guacamole-auth-jdbc-1.5.5/mysql/guacamole-auth-jdbc-mysql-1.5.5.jar /etc/guacamole/extensions/
sudo cp mysql-connector-j-8.0.33/mysql-connector-j-8.0.33.jar /etc/guacamole/lib/

# Set ownership
sudo chown -R tomcat:tomcat /etc/guacamole
```

#### Initialize Database Schema

```bash
# Import database schema
cat guacamole-auth-jdbc-1.5.5/mysql/schema/001-create-schema.sql \
    guacamole-auth-jdbc-1.5.5/mysql/schema/002-create-admin-user.sql \
    | sudo mysql -u root guacamole_db
```

#### Create Guacamole Configuration

```bash
# Create main configuration file
sudo tee /etc/guacamole/guacamole.properties > /dev/null << 'EOF'
# Hostname and port of guacamole proxy
guacd-hostname: localhost
guacd-port: 4822

# Location to read extra .jar's from
lib-directory: /etc/guacamole/lib

# MySQL properties
mysql-hostname: localhost
mysql-port: 3306
mysql-database: guacamole_db
mysql-username: guacamole_user
mysql-password: guacamole_pass

# Additional driver properties
mysql-default-max-connections-per-user: 0
mysql-default-max-group-connections-per-user: 0
EOF
```

### 6. Configure Nginx Reverse Proxy

#### Generate SSL Certificate

```bash
# Create self-signed SSL certificate
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/ssl/private/guacamole.key \
  -out /etc/ssl/certs/guacamole.crt \
  -subj "/C=US/ST=State/L=City/O=Organization/CN=localhost"
```

#### Create Nginx Configuration

```bash
# Create Nginx site configuration
sudo tee /etc/nginx/sites-available/guacamole-proxy > /dev/null << 'EOF'
upstream guacamole_backend {
    server localhost:8080;
    keepalive 32;
}

server {
    listen 80;
    server_name localhost;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl http2;
    server_name localhost;

    # SSL configuration
    ssl_certificate /etc/ssl/certs/guacamole.crt;
    ssl_certificate_key /etc/ssl/private/guacamole.key;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_ciphers HIGH:!aNULL:!MD5;
    ssl_prefer_server_ciphers on;

    # Security headers
    add_header X-Frame-Options SAMEORIGIN;
    add_header X-Content-Type-Options nosniff;
    add_header X-XSS-Protection "1; mode=block";
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;

    # Proxy configuration for Guacamole
    location /guacamole/ {
        proxy_pass http://guacamole_backend/guacamole/;
        proxy_buffering off;
        proxy_http_version 1.1;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $http_connection;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Host $host;
        access_log /var/log/nginx/guacamole.access.log;
        error_log /var/log/nginx/guacamole.error.log;
    }

    # WebSocket support for Guacamole
    location /guacamole/websocket-tunnel {
        proxy_pass http://guacamole_backend/guacamole/websocket-tunnel;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 86400;
    }

    # Default location
    location / {
        return 301 /guacamole/;
    }
}
EOF

# Enable site and test configuration
sudo ln -sf /etc/nginx/sites-available/guacamole-proxy /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl reload nginx
```

### 7. Start All Services

```bash
# Restart services to ensure proper startup order
sudo systemctl restart mariadb guacd tomcat nginx

# Verify all services are running
sudo systemctl status mariadb guacd tomcat nginx
```

## Testing and Validation

### Service Status Check

```bash
# Check all services are running
sudo systemctl status mariadb guacd tomcat nginx

# Check listening ports
sudo netstat -tlnp | grep -E ":(80|443|8080|4822|3306)"
```

### Connectivity Tests

```bash
# Test direct Tomcat access
curl -I http://localhost:8080/guacamole/

# Test through proxy (HTTP redirect)
curl -I http://localhost/

# Test HTTPS proxy access
curl -k -I https://localhost/guacamole/
```

### Web Access

1. **Direct Access**: `http://localhost:8080/guacamole/`
2. **Proxy Access**: `https://localhost/guacamole/`
3. **Default Credentials**: `guacadmin` / `guacadmin`

## Configuration Files

### Important Configuration Locations

- **Tomcat Config**: `/etc/systemd/system/tomcat.service`
- **Guacamole Config**: `/etc/guacamole/guacamole.properties`
- **Nginx Config**: `/etc/nginx/sites-available/guacamole-proxy`
- **guacd Config**: `/etc/systemd/system/guacd.service`
- **SSL Certificates**: `/etc/ssl/certs/guacamole.crt`, `/etc/ssl/private/guacamole.key`

### Log Files

- **Tomcat Logs**: `/opt/tomcat/logs/catalina.out`
- **Guacamole Logs**: Check via Tomcat logs
- **Nginx Logs**: `/var/log/nginx/guacamole.access.log`, `/var/log/nginx/guacamole.error.log`
- **guacd Logs**: `journalctl -u guacd`

## Troubleshooting

### Common Issues

1. **Guacamole 404 Error**: Ensure Tomcat 9 is used (not Tomcat 10) due to Jakarta EE compatibility
2. **Database Connection Issues**: Verify MariaDB is running and credentials are correct
3. **SSL Issues**: Ensure certificate files have correct permissions
4. **WebSocket Issues**: Check Nginx WebSocket proxy configuration

### Service Commands

```bash
# Restart individual services
sudo systemctl restart mariadb
sudo systemctl restart guacd
sudo systemctl restart tomcat
sudo systemctl restart nginx

# View service logs
sudo journalctl -u tomcat -f
sudo journalctl -u guacd -f
sudo tail -f /var/log/nginx/guacamole.error.log
```

## Security Considerations

1. **Change default passwords** immediately after installation
2. **Use proper SSL certificates** in production (not self-signed)
3. **Configure firewall** to restrict access to internal services
4. **Regular updates** of all components
5. **Monitor access logs** for suspicious activity

## Rollback Strategy

### Quick Rollback Commands

```bash
# Stop all services
sudo systemctl stop nginx tomcat guacd mariadb

# Disable services
sudo systemctl disable nginx tomcat guacd mariadb

# Remove systemd files
sudo rm -f /etc/systemd/system/tomcat.service
sudo rm -f /etc/systemd/system/guacd.service

# Remove installation directories
sudo rm -rf /opt/tomcat
sudo rm -rf /etc/guacamole
sudo rm -f /etc/nginx/sites-available/guacamole-proxy
sudo rm -f /etc/nginx/sites-enabled/guacamole-proxy

# Remove database
sudo mysql -u root -e "DROP DATABASE IF EXISTS guacamole_db; DROP USER IF EXISTS 'guacamole_user'@'localhost';"

# Reload systemd
sudo systemctl daemon-reload
```

### Backup Strategy

Before making changes, create backups:

```bash
# Backup configuration files
sudo cp -r /etc/guacamole /etc/guacamole.backup
sudo cp -r /opt/tomcat /opt/tomcat.backup
sudo cp /etc/nginx/sites-available/guacamole-proxy /etc/nginx/sites-available/guacamole-proxy.backup

# Backup database
mysqldump -u root guacamole_db > guacamole_db_backup.sql
```

## Version Information

- **Apache Guacamole**: 1.5.5
- **Apache Tomcat**: 9.0.96
- **Nginx**: 1.22.1 
- **MariaDB**: 10.11.x
- **Java**: OpenJDK 17

## Next Steps

1. Configure remote desktop connections in Guacamole web interface
2. Set up user authentication (LDAP, SAML, etc.)
3. Configure SSL with proper certificates
4. Set up monitoring and logging
5. Configure backup procedures

---

**Installation Date**: 2025-09-17  
**Last Updated**: 2025-09-17  
**Author**: AI Assistant  
**Environment**: Debian GNU/Linux 12 (bookworm)