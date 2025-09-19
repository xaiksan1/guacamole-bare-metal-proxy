#!/bin/bash

# Guacamole Bare Metal Proxy Rollback Script
# Author: AI Assistant
# Date: 2025-09-18

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_root() {
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root or with sudo"
        exit 1
    fi
}

confirm_rollback() {
    echo -e "${RED}WARNING: This will completely remove the Guacamole installation!${NC}"
    echo "This action cannot be undone without a backup."
    echo
    read -p "Are you sure you want to proceed? (yes/no): " confirmation
    
    if [[ $confirmation != "yes" ]]; then
        log_info "Rollback cancelled by user"
        exit 0
    fi
}

stop_services() {
    log_info "Stopping all services..."
    
    for service in nginx tomcat guacd mariadb; do
        if systemctl is-active --quiet $service; then
            systemctl stop $service
            log_info "Stopped $service"
        fi
    done
    
    log_success "All services stopped"
}

disable_services() {
    log_info "Disabling services..."
    
    for service in nginx tomcat guacd mariadb; do
        if systemctl is-enabled --quiet $service 2>/dev/null; then
            systemctl disable $service 2>/dev/null || true
            log_info "Disabled $service"
        fi
    done
    
    log_success "Services disabled"
}

remove_systemd_files() {
    log_info "Removing custom systemd service files..."
    
    for service in tomcat guacd; do
        if [ -f "/etc/systemd/system/${service}.service" ]; then
            rm -f "/etc/systemd/system/${service}.service"
            log_info "Removed ${service}.service"
        fi
    done
    
    systemctl daemon-reload
    log_success "Systemd files removed"
}

remove_installations() {
    log_info "Removing installation directories..."
    
    # Remove Tomcat
    if [ -d "/opt/tomcat" ]; then
        rm -rf /opt/tomcat
        log_info "Removed Tomcat installation"
    fi
    
    # Remove Guacamole configuration
    if [ -d "/etc/guacamole" ]; then
        rm -rf /etc/guacamole
        log_info "Removed Guacamole configuration"
    fi
    
    # Remove Nginx site configuration
    if [ -f "/etc/nginx/sites-available/guacamole-proxy" ]; then
        rm -f /etc/nginx/sites-available/guacamole-proxy
        log_info "Removed Nginx site configuration"
    fi
    
    if [ -L "/etc/nginx/sites-enabled/guacamole-proxy" ]; then
        rm -f /etc/nginx/sites-enabled/guacamole-proxy
        log_info "Removed Nginx site link"
    fi
    
    # Restore default Nginx site
    if [ -f "/etc/nginx/sites-available/default" ] && [ ! -L "/etc/nginx/sites-enabled/default" ]; then
        ln -sf /etc/nginx/sites-available/default /etc/nginx/sites-enabled/
        log_info "Restored default Nginx site"
    fi
    
    log_success "Installation directories removed"
}

remove_ssl_certificates() {
    log_info "Removing SSL certificates..."
    
    if [ -f "/etc/ssl/certs/guacamole.crt" ]; then
        rm -f /etc/ssl/certs/guacamole.crt
        log_info "Removed SSL certificate"
    fi
    
    if [ -f "/etc/ssl/private/guacamole.key" ]; then
        rm -f /etc/ssl/private/guacamole.key
        log_info "Removed SSL private key"
    fi
    
    log_success "SSL certificates removed"
}

remove_database() {
    log_info "Removing Guacamole database..."
    
    if command -v mysql &> /dev/null; then
        mysql -u root <<EOF 2>/dev/null || log_warning "Failed to remove database"
DROP DATABASE IF EXISTS guacamole_db;
DROP USER IF EXISTS 'guacamole_user'@'localhost';
FLUSH PRIVILEGES;
EOF
        log_info "Removed database and user"
    fi
    
    log_success "Database cleanup completed"
}

remove_users() {
    log_info "Removing system users..."
    
    if id "tomcat" &>/dev/null; then
        userdel -r tomcat 2>/dev/null || userdel tomcat 2>/dev/null || log_warning "Failed to remove tomcat user"
        log_info "Removed tomcat user"
    fi
    
    log_success "System users removed"
}

remove_guacamole_binaries() {
    log_info "Removing Guacamole server binaries..."
    
    # Remove guacd binary
    if [ -f "/usr/local/sbin/guacd" ]; then
        rm -f /usr/local/sbin/guacd
        log_info "Removed guacd binary"
    fi
    
    # Remove Guacamole libraries
    find /usr/local/lib -name "*guac*" -delete 2>/dev/null || true
    find /usr/local/include -name "guacamole" -type d -exec rm -rf {} + 2>/dev/null || true
    
    # Update library cache
    ldconfig 2>/dev/null || true
    
    log_success "Guacamole binaries removed"
}

restart_remaining_services() {
    log_info "Restarting remaining services..."
    
    # Test and restart Nginx if it was already running
    if nginx -t 2>/dev/null; then
        systemctl start nginx || log_warning "Failed to restart Nginx"
        log_info "Restarted Nginx"
    else
        log_warning "Nginx configuration test failed, not starting"
    fi
    
    log_success "Service restart completed"
}

print_summary() {
    echo
    echo "=================================================="
    echo "     Guacamole Rollback Completed Successfully"
    echo "=================================================="
    echo
    echo -e "${GREEN}Removed components:${NC}"
    echo "  ✓ Apache Tomcat 9"
    echo "  ✓ Apache Guacamole"
    echo "  ✓ guacd daemon"
    echo "  ✓ Guacamole database and user"
    echo "  ✓ Custom systemd services"
    echo "  ✓ Nginx proxy configuration"
    echo "  ✓ SSL certificates"
    echo "  ✓ System users (tomcat)"
    echo
    echo -e "${YELLOW}Remaining components:${NC}"
    echo "  - Nginx (base installation)"
    echo "  - MariaDB (base installation)"
    echo "  - System dependencies (build tools, libraries)"
    echo
    echo -e "${BLUE}To remove remaining components:${NC}"
    echo "  sudo apt autoremove --purge nginx mariadb-server"
    echo "  sudo apt autoremove build-essential libcairo2-dev ..."
    echo
    echo "Rollback completed successfully!"
}

# Main rollback flow
main() {
    log_info "Starting Guacamole rollback..."
    
    check_root
    confirm_rollback
    stop_services
    disable_services
    remove_systemd_files
    remove_installations
    remove_ssl_certificates
    remove_database
    remove_users
    remove_guacamole_binaries
    restart_remaining_services
    print_summary
}

# Run main function if script is executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi