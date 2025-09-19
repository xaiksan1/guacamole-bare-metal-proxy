# Troubleshooting Guide

This guide covers common issues and their solutions for the Guacamole Bare Metal Proxy setup.

## Common Issues

### 1. Guacamole Returns 404 Error

**Problem**: Accessing `/guacamole/` returns a 404 error.

**Cause**: Usually caused by Tomcat 10+ Jakarta EE compatibility issues.

**Solution**:
```bash
# Verify Tomcat version (should be 9.x)
/opt/tomcat/bin/version.sh

# If Tomcat 10+, downgrade to Tomcat 9
sudo systemctl stop tomcat
sudo rm -rf /opt/tomcat/*
# Follow installation guide to install Tomcat 9.0.96
```

### 2. Database Connection Failed

**Problem**: Guacamole cannot connect to the database.

**Diagnosis**:
```bash
# Check MariaDB status
sudo systemctl status mariadb

# Test database connection
mysql -u guacamole_user -p guacamole_db
```

**Solutions**:

**A. MariaDB not running**:
```bash
sudo systemctl start mariadb
sudo systemctl enable mariadb
```

**B. Wrong credentials**:
```bash
# Reset database user
sudo mysql -u root
```
```sql
DROP USER IF EXISTS 'guacamole_user'@'localhost';
CREATE USER 'guacamole_user'@'localhost' IDENTIFIED BY 'guacamole_pass';
GRANT SELECT,INSERT,UPDATE,DELETE ON guacamole_db.* TO 'guacamole_user'@'localhost';
FLUSH PRIVILEGES;
EXIT;
```

**C. Database doesn't exist**:
```bash
# Recreate database and schema
sudo mysql -u root -e "CREATE DATABASE IF NOT EXISTS guacamole_db;"

# Re-import schema
cd /tmp
wget https://archive.apache.org/dist/guacamole/1.5.5/binary/guacamole-auth-jdbc-1.5.5.tar.gz
tar -xzf guacamole-auth-jdbc-1.5.5.tar.gz
cat guacamole-auth-jdbc-1.5.5/mysql/schema/*.sql | sudo mysql -u root guacamole_db
```

### 3. SSL Certificate Issues

**Problem**: Browser shows SSL certificate warnings or connection fails.

**Diagnosis**:
```bash
# Check certificate files exist and have correct permissions
ls -la /etc/ssl/certs/guacamole.crt /etc/ssl/private/guacamole.key

# Test SSL configuration
sudo nginx -t
```

**Solutions**:

**A. Regenerate self-signed certificate**:
```bash
sudo openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout /etc/ssl/private/guacamole.key \
  -out /etc/ssl/certs/guacamole.crt \
  -subj "/C=US/ST=State/L=City/O=Organization/CN=localhost"
```

**B. Fix permissions**:
```bash
sudo chmod 644 /etc/ssl/certs/guacamole.crt
sudo chmod 600 /etc/ssl/private/guacamole.key
sudo chown root:root /etc/ssl/certs/guacamole.crt
sudo chown root:root /etc/ssl/private/guacamole.key
```

### 4. WebSocket Connection Issues

**Problem**: Remote desktop connections fail or disconnect frequently.

**Diagnosis**:
```bash
# Check WebSocket proxy configuration
sudo nginx -T | grep -A 20 "websocket-tunnel"

# Monitor Nginx logs
sudo tail -f /var/log/nginx/guacamole.error.log
```

**Solution**:
Verify the WebSocket configuration in `/etc/nginx/sites-available/guacamole-proxy`:
```nginx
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
```

### 5. guacd Service Not Running

**Problem**: guacd daemon fails to start.

**Diagnosis**:
```bash
# Check service status
sudo systemctl status guacd

# Check logs
sudo journalctl -u guacd -n 50
```

**Solutions**:

**A. Binary not found**:
```bash
# Verify guacd exists
ls -la /usr/local/sbin/guacd

# If missing, rebuild Guacamole server
# Follow installation guide section 4
```

**B. Permission issues**:
```bash
# Fix ownership and permissions
sudo chown daemon:daemon /usr/local/sbin/guacd
sudo chmod 755 /usr/local/sbin/guacd
```

### 6. Tomcat Service Issues

**Problem**: Tomcat fails to start or deploy Guacamole.

**Diagnosis**:
```bash
# Check Tomcat logs
sudo tail -50 /opt/tomcat/logs/catalina.out

# Check Java version compatibility
java --version
```

**Solutions**:

**A. Java version mismatch**:
Ensure Java 17 is installed and JAVA_HOME is set correctly in the systemd service.

**B. Permission issues**:
```bash
# Fix Tomcat ownership
sudo chown -R tomcat:tomcat /opt/tomcat
sudo chown -R tomcat:tomcat /etc/guacamole
```

**C. Memory issues**:
Increase heap size in `/etc/systemd/system/tomcat.service`:
```
Environment="CATALINA_OPTS=-Xms1024M -Xmx2048M -server -XX:+UseParallelGC"
```

### 7. Nginx Configuration Errors

**Problem**: Nginx fails to start or proxy requests.

**Diagnosis**:
```bash
# Test configuration
sudo nginx -t

# Check error logs
sudo tail -f /var/log/nginx/error.log
```

**Solutions**:

**A. Configuration syntax error**:
```bash
# Restore working configuration
sudo cp /path/to/backup/guacamole-proxy /etc/nginx/sites-available/
sudo systemctl reload nginx
```

**B. Port conflicts**:
```bash
# Check what's using ports 80/443
sudo netstat -tlnp | grep -E ":80|:443"
```

## Service Management Commands

### Check All Services
```bash
sudo systemctl status mariadb guacd tomcat nginx
```

### Restart All Services (in order)
```bash
sudo systemctl restart mariadb
sudo systemctl restart guacd
sudo systemctl restart tomcat
sudo systemctl restart nginx
```

### View Logs
```bash
# Tomcat logs
sudo tail -f /opt/tomcat/logs/catalina.out

# guacd logs
sudo journalctl -u guacd -f

# Nginx logs
sudo tail -f /var/log/nginx/guacamole.access.log
sudo tail -f /var/log/nginx/guacamole.error.log

# System logs
sudo journalctl -u tomcat -f
```

## Port Verification

Check that all required ports are listening:
```bash
sudo netstat -tlnp | grep -E ":(80|443|8080|4822|3306)"
```

Expected output:
- `:80` - Nginx (HTTP redirect)
- `:443` - Nginx (HTTPS)
- `:8080` - Tomcat
- `:4822` - guacd
- `:3306` - MariaDB

## Performance Issues

### High Memory Usage
```bash
# Monitor memory usage
free -h
top -p $(pgrep -f tomcat)

# Adjust Tomcat heap size
sudo systemctl edit tomcat
```

### Slow Connections
```bash
# Check system resources
htop
iostat -x 1

# Monitor network connections
ss -tuln
```

## Recovery Procedures

### Complete Service Reset
```bash
# Stop all services
sudo systemctl stop nginx tomcat guacd mariadb

# Clear Tomcat work directory
sudo rm -rf /opt/tomcat/work/*
sudo rm -rf /opt/tomcat/temp/*

# Start services in order
sudo systemctl start mariadb
sleep 5
sudo systemctl start guacd
sleep 5
sudo systemctl start tomcat
sleep 10
sudo systemctl start nginx
```

### Configuration Backup and Restore
```bash
# Create backup
sudo ./scripts/backup.sh

# List available backups
ls -la /var/backups/guacamole-*

# Restore from backup (manual process)
# Copy files from backup directory to original locations
```

## Getting Help

If issues persist:

1. Check the [Installation Guide](installation-guide.md)
2. Review service logs carefully
3. Verify all prerequisites are met
4. Test each component individually
5. Create an issue on the GitHub repository with:
   - Error messages
   - Service status output
   - Relevant log entries
   - System information

## Advanced Debugging

### Enable Debug Logging

**Guacamole Debug Logging**:
Add to `/etc/guacamole/guacamole.properties`:
```properties
log-level: debug
```

**Nginx Debug Logging**:
Add to nginx configuration:
```nginx
error_log /var/log/nginx/guacamole.error.log debug;
```

**Tomcat Debug Logging**:
Modify `/opt/tomcat/conf/logging.properties`:
```properties
org.apache.guacamole.level = FINE
```

### Network Debugging
```bash
# Test connectivity between components
curl -I http://localhost:8080/guacamole/
telnet localhost 4822
mysql -h localhost -u guacamole_user -p guacamole_db

# Monitor network traffic
sudo tcpdump -i lo port 8080
```

Remember to disable debug logging after troubleshooting to avoid excessive log growth.