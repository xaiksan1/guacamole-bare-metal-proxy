#!/bin/bash

# Guacamole Bare Metal Proxy Chain Installation Script
# Author: AI Assistant
# Date: 2025-09-18
# Description: Automated installation script for Apache Guacamole with Nginx reverse proxy

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration variables
GUACAMOLE_VERSION="1.5.5"
TOMCAT_VERSION="9.0.96"
MYSQL_CONNECTOR_VERSION="8.0.33"
DB_NAME="guacamole_db"
DB_USER="guacamole_user"
DB_PASS="guacamole_pass"

# Helper functions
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

check_system() {
    log_info "Checking system requirements..."
    
    # Check if running on Debian/Ubuntu
    if ! command -v apt &> /dev/null; then
        log_error "This script requires a Debian-based system with apt package manager"
        exit 1
    fi
    
    # Check Java installation
    if ! command -v java &> /dev/null; then
        log_error "Java is required but not installed. Please install OpenJDK 17"
        exit 1
    fi
    
    log_success "System requirements check passed"
}

install_dependencies() {
    log_info "Installing system dependencies..."
    
    apt update
    apt install -y nginx mariadb-server build-essential \
        libcairo2-dev libjpeg62-turbo-dev libpng-dev libtool-bin \
        libossp-uuid-dev libvncserver-dev freerdp2-dev libssh2-1-dev \
        libtelnet-dev libwebsockets-dev libpulse-dev libvorbis-dev \
        libwebp-dev libssl-dev libpango1.0-dev libswscale-dev \
        libavcodec-dev libavutil-dev wget curl
    
    log_success "Dependencies installed successfully"
}

setup_database() {
    log_info "Setting up MariaDB database..."
    
    # Secure MariaDB installation (automated)
    mysql_secure_installation <<EOF

y
n
y
y
y
y
EOF

    # Create database and user
    mysql -u root <<EOF
CREATE DATABASE IF NOT EXISTS ${DB_NAME};
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT SELECT,INSERT,UPDATE,DELETE ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
EOF

    log_success "MariaDB setup completed"
}

install_tomcat() {
    log_info "Installing Apache Tomcat ${TOMCAT_VERSION}..."
    
    # Create tomcat user
    useradd -m -U -d /opt/tomcat -s /bin/false tomcat 2>/dev/null || true
    
    # Download and install Tomcat
    cd /tmp
    wget -q "https://archive.apache.org/dist/tomcat/tomcat-9/v${TOMCAT_VERSION}/bin/apache-tomcat-${TOMCAT_VERSION}.tar.gz"
    
    mkdir -p /opt/tomcat
    tar -xzf "apache-tomcat-${TOMCAT_VERSION}.tar.gz" -C /opt/tomcat --strip-components=1
    chown -R tomcat:tomcat /opt/tomcat
    
    # Install systemd service
    cp ../configs/systemd/tomcat.service /etc/systemd/system/
    systemctl daemon-reload
    systemctl enable tomcat
    
    log_success "Tomcat installation completed"
}

install_guacamole_server() {
    log_info "Building and installing Guacamole server..."
    
    cd /tmp
    wget -q "https://archive.apache.org/dist/guacamole/${GUACAMOLE_VERSION}/source/guacamole-server-${GUACAMOLE_VERSION}.tar.gz"
    tar -xzf "guacamole-server-${GUACAMOLE_VERSION}.tar.gz"
    cd "guacamole-server-${GUACAMOLE_VERSION}"
    
    ./configure --with-init-dir=/etc/init.d
    make -j$(nproc)
    make install
    ldconfig
    
    # Install systemd service
    cp ../../configs/systemd/guacd.service /etc/systemd/system/
    systemctl daemon-reload
    systemctl enable guacd
    
    log_success "Guacamole server installation completed"
}

install_guacamole_client() {
    log_info "Installing Guacamole client..."
    
    cd /tmp
    
    # Download Guacamole client
    wget -q "https://archive.apache.org/dist/guacamole/${GUACAMOLE_VERSION}/binary/guacamole-${GUACAMOLE_VERSION}.war"
    wget -q "https://archive.apache.org/dist/guacamole/${GUACAMOLE_VERSION}/binary/guacamole-auth-jdbc-${GUACAMOLE_VERSION}.tar.gz"
    wget -q "https://dev.mysql.com/get/Downloads/Connector-J/mysql-connector-j-${MYSQL_CONNECTOR_VERSION}.tar.gz"
    
    tar -xzf "guacamole-auth-jdbc-${GUACAMOLE_VERSION}.tar.gz"
    tar -xzf "mysql-connector-j-${MYSQL_CONNECTOR_VERSION}.tar.gz"
    
    # Create configuration directories
    mkdir -p /etc/guacamole/{extensions,lib}
    
    # Deploy components
    cp "guacamole-${GUACAMOLE_VERSION}.war" /opt/tomcat/webapps/guacamole.war
    cp "guacamole-auth-jdbc-${GUACAMOLE_VERSION}/mysql/guacamole-auth-jdbc-mysql-${GUACAMOLE_VERSION}.jar" /etc/guacamole/extensions/
    cp "mysql-connector-j-${MYSQL_CONNECTOR_VERSION}/mysql-connector-j-${MYSQL_CONNECTOR_VERSION}.jar" /etc/guacamole/lib/
    
    # Install configuration
    cp ../configs/guacamole/guacamole.properties /etc/guacamole/
    chown -R tomcat:tomcat /etc/guacamole
    
    # Initialize database schema
    cat "guacamole-auth-jdbc-${GUACAMOLE_VERSION}/mysql/schema/001-create-schema.sql" \
        "guacamole-auth-jdbc-${GUACAMOLE_VERSION}/mysql/schema/002-create-admin-user.sql" \
        | mysql -u root ${DB_NAME}
    
    log_success "Guacamole client installation completed"
}

setup_nginx() {
    log_info "Setting up Nginx reverse proxy..."
    
    # Generate SSL certificate
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /etc/ssl/private/guacamole.key \
        -out /etc/ssl/certs/guacamole.crt \
        -subj "/C=US/ST=State/L=City/O=Organization/CN=localhost"
    
    # Install Nginx configuration
    cp ../configs/nginx/guacamole-proxy /etc/nginx/sites-available/
    ln -sf /etc/nginx/sites-available/guacamole-proxy /etc/nginx/sites-enabled/
    rm -f /etc/nginx/sites-enabled/default
    
    # Test configuration
    nginx -t
    
    log_success "Nginx setup completed"
}

start_services() {
    log_info "Starting all services..."
    
    systemctl start mariadb
    systemctl start guacd
    systemctl start tomcat
    systemctl start nginx
    
    # Wait for services to start
    sleep 10
    
    log_success "All services started"
}

verify_installation() {
    log_info "Verifying installation..."
    
    # Check service status
    for service in mariadb guacd tomcat nginx; do
        if systemctl is-active --quiet $service; then
            log_success "$service is running"
        else
            log_error "$service is not running"
            return 1
        fi
    done
    
    # Test web access
    if curl -k -f -s https://localhost/guacamole/ > /dev/null; then
        log_success "Web interface is accessible"
    else
        log_warning "Web interface may not be fully ready yet"
    fi
    
    log_success "Installation verification completed"
}

print_summary() {
    echo
    echo "=================================================="
    echo "  Guacamole Bare Metal Proxy Installation Complete"
    echo "=================================================="
    echo
    echo -e "${GREEN}Access URLs:${NC}"
    echo "  - HTTPS: https://localhost/guacamole/"
    echo "  - HTTP (redirects): http://localhost/"
    echo
    echo -e "${GREEN}Default Credentials:${NC}"
    echo "  - Username: guacadmin"
    echo "  - Password: guacadmin"
    echo
    echo -e "${YELLOW}Important:${NC}"
    echo "  - Change default passwords immediately"
    echo "  - Configure firewall rules as needed"
    echo "  - Review SSL certificate configuration"
    echo
    echo -e "${BLUE}Service Management:${NC}"
    echo "  - Status: systemctl status mariadb guacd tomcat nginx"
    echo "  - Logs: journalctl -u <service-name>"
    echo
    echo "Installation completed successfully!"
}

# Main installation flow
main() {
    log_info "Starting Guacamole Bare Metal Proxy installation..."
    
    check_root
    check_system
    install_dependencies
    setup_database
    install_tomcat
    install_guacamole_server
    install_guacamole_client
    setup_nginx
    start_services
    verify_installation
    print_summary
}

# Run main function if script is executed directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi