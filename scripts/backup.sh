#!/bin/bash

# Guacamole Bare Metal Proxy Backup Script
# Author: AI Assistant
# Date: 2025-09-18

set -e

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

BACKUP_DIR="/var/backups/guacamole-$(date +%Y%m%d-%H%M%S)"

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

create_backup() {
    log_info "Creating backup in ${BACKUP_DIR}..."
    
    mkdir -p "${BACKUP_DIR}"/{configs,database,ssl}
    
    # Backup configuration files
    if [ -d "/etc/guacamole" ]; then
        cp -r /etc/guacamole "${BACKUP_DIR}/configs/"
        log_info "Backed up Guacamole configuration"
    fi
    
    if [ -d "/opt/tomcat" ]; then
        cp -r /opt/tomcat "${BACKUP_DIR}/configs/"
        log_info "Backed up Tomcat configuration"
    fi
    
    if [ -f "/etc/nginx/sites-available/guacamole-proxy" ]; then
        cp /etc/nginx/sites-available/guacamole-proxy "${BACKUP_DIR}/configs/"
        log_info "Backed up Nginx configuration"
    fi
    
    # Backup systemd service files
    mkdir -p "${BACKUP_DIR}/configs/systemd"
    for service in tomcat guacd; do
        if [ -f "/etc/systemd/system/${service}.service" ]; then
            cp "/etc/systemd/system/${service}.service" "${BACKUP_DIR}/configs/systemd/"
        fi
    done
    log_info "Backed up systemd service files"
    
    # Backup SSL certificates
    if [ -f "/etc/ssl/certs/guacamole.crt" ]; then
        cp /etc/ssl/certs/guacamole.crt "${BACKUP_DIR}/ssl/"
        cp /etc/ssl/private/guacamole.key "${BACKUP_DIR}/ssl/"
        log_info "Backed up SSL certificates"
    fi
    
    # Backup database
    if command -v mysqldump &> /dev/null; then
        mysqldump -u root guacamole_db > "${BACKUP_DIR}/database/guacamole_db.sql" 2>/dev/null || log_warning "Failed to backup database"
        log_info "Backed up database"
    fi
    
    # Create backup info file
    cat > "${BACKUP_DIR}/backup_info.txt" << EOF
Backup Information
==================
Date: $(date)
Hostname: $(hostname)
User: $(whoami)
Guacamole Version: 1.5.5
Tomcat Version: 9.0.96

Files backed up:
$(find "${BACKUP_DIR}" -type f | sed "s|${BACKUP_DIR}/||")
EOF

    log_success "Backup created successfully at ${BACKUP_DIR}"
    echo "Total backup size: $(du -sh ${BACKUP_DIR} | cut -f1)"
}

main() {
    log_info "Starting Guacamole backup..."
    create_backup
    log_success "Backup completed successfully!"
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi