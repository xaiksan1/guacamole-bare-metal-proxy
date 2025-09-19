# Guacamole Bare Metal Proxy Chain

A complete installation and configuration guide for setting up Apache Guacamole with a bare metal proxy chain using Nginx, Tomcat, and MariaDB on Debian GNU/Linux.

## 🏗️ Architecture

```
Internet → Nginx (443/80) → Tomcat 9 (8080) → Guacamole → guacd (4822) → Remote Hosts
                ↓
          SSL Termination
```

## 🚀 Features

- **Reverse Proxy Chain**: Nginx as SSL-terminating reverse proxy
- **High Performance**: Tomcat 9 application server with optimized configuration
- **Security**: SSL/TLS encryption, security headers, and database authentication
- **WebSocket Support**: Real-time connections for remote desktop sessions
- **Database Backend**: MariaDB for user management and connection storage
- **Protocol Support**: RDP, SSH, VNC, Telnet, and Kubernetes connections

## 📋 Components

1. **Nginx** - Reverse proxy with SSL termination
2. **Apache Tomcat 9** - Java application server
3. **Apache Guacamole 1.5.5** - Remote desktop gateway
4. **guacd** - Guacamole proxy daemon
5. **MariaDB** - Database backend

## 🛠️ Quick Start

### Prerequisites

- Debian GNU/Linux 12 (bookworm)
- Java 17 OpenJDK
- Root or sudo access

### Installation

```bash
# Clone the repository
git clone https://github.com/your-username/guacamole-bare-metal-proxy.git
cd guacamole-bare-metal-proxy

# Run the installation script
chmod +x scripts/install.sh
sudo ./scripts/install.sh
```

### Manual Installation

For step-by-step manual installation, see the [Installation Guide](docs/installation-guide.md).

## 🔧 Configuration

### Default Access

- **Web Interface**: `https://localhost/guacamole/`
- **Default Credentials**: `guacadmin` / `guacadmin`

### Important Configuration Files

- **Tomcat**: `/etc/systemd/system/tomcat.service`
- **Guacamole**: `/etc/guacamole/guacamole.properties`
- **Nginx**: `/etc/nginx/sites-available/guacamole-proxy`
- **SSL Certificates**: `/etc/ssl/certs/guacamole.crt`

## 📁 Repository Structure

```
.
├── README.md
├── docs/
│   ├── installation-guide.md
│   ├── troubleshooting.md
│   └── security-guide.md
├── configs/
│   ├── nginx/
│   ├── tomcat/
│   ├── guacamole/
│   └── systemd/
└── scripts/
    ├── install.sh
    ├── backup.sh
    └── rollback.sh
```

## 🔒 Security

- SSL/TLS encryption with configurable certificates
- Security headers (XSS, CSRF, HSTS protection)
- Database authentication with user management
- Configurable firewall rules
- Access logging and monitoring

## 🚨 Troubleshooting

Common issues and solutions:

1. **404 Error**: Ensure Tomcat 9 is used (Jakarta EE compatibility issue with Tomcat 10)
2. **Database Connection**: Verify MariaDB credentials and service status
3. **SSL Issues**: Check certificate permissions and paths
4. **WebSocket Problems**: Verify Nginx WebSocket proxy configuration

For detailed troubleshooting, see [troubleshooting.md](docs/troubleshooting.md).

## 🔄 Backup and Rollback

### Quick Backup
```bash
./scripts/backup.sh
```

### Quick Rollback
```bash
./scripts/rollback.sh
```

## 📊 Monitoring

- **Service Status**: `systemctl status mariadb guacd tomcat nginx`
- **Logs**: 
  - Tomcat: `/opt/tomcat/logs/catalina.out`
  - Nginx: `/var/log/nginx/guacamole.*.log`
  - guacd: `journalctl -u guacd`

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## 📄 License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## 🙏 Acknowledgments

- Apache Guacamole Team for the excellent remote desktop gateway
- Apache Software Foundation for Tomcat
- Nginx team for the robust reverse proxy
- MariaDB Foundation for the reliable database system

## 📞 Support

For support and questions:

- Create an [Issue](https://github.com/your-username/guacamole-bare-metal-proxy/issues)
- Check the [Wiki](https://github.com/your-username/guacamole-bare-metal-proxy/wiki)
- Review the [Installation Guide](docs/installation-guide.md)

---

**⚡ Built for bare metal performance and security**