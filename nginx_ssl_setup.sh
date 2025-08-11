#!/bin/bash

# 确保脚本以 root 权限运行
if [ "$(id -u)" != "0" ]; then
    echo "错误：此脚本需要以 root 权限运行。请使用 sudo 或切换到 root 用户。" 1>&2
    exit 1
fi

# 检查并安装必要的软件
install_packages() {
    echo "正在更新系统并安装必要组件..."
    
    # 更新系统包
    apt update -y && apt upgrade -y
    
    # 安装 Nginx
    if ! command -v nginx &> /dev/null; then
        echo "安装 Nginx..."
        apt install -y nginx
        systemctl start nginx
        systemctl enable nginx
    else
        echo "Nginx 已安装"
    fi
    
    # 安装 Certbot 和 Nginx 插件
    if ! command -v certbot &> /dev/null; then
        echo "安装 Certbot..."
        apt install -y certbot python3-certbot-nginx
    else
        echo "Certbot 已安装"
    fi
}

# 配置 Nginx 站点
configure_nginx() {
    read -p "请输入您的域名（例如：example.com）: " DOMAIN
    read -p "请输入您的网站根目录（默认：/var/www/$DOMAIN）: " WEB_ROOT
    
    # 设置默认网站根目录
    if [ -z "$WEB_ROOT" ]; then
        WEB_ROOT="/var/www/$DOMAIN"
    fi
    
    # 创建网站根目录
    mkdir -p $WEB_ROOT
    chown -R www-data:www-data $WEB_ROOT
    chmod -R 755 $WEB_ROOT
    
    # 创建默认首页
    echo "<html>
    <head>
        <title>Welcome to $DOMAIN</title>
    </head>
    <body>
        <h1>成功！$DOMAIN 的服务器配置已生效！</h1>
    </body>
    </html>" > $WEB_ROOT/index.html
    
    # 创建 Nginx 配置文件
    NGINX_CONF="/etc/nginx/sites-available/$DOMAIN"
    
    echo "server {
        listen 80;
        server_name $DOMAIN www.$DOMAIN;
        
        root $WEB_ROOT;
        index index.html index.htm index.nginx-debian.html;
        
        location / {
            try_files \$uri \$uri/ =404;
        }
    }" > $NGINX_CONF
    
    # 启用站点配置
    if [ ! -L "/etc/nginx/sites-enabled/$DOMAIN" ]; then
        ln -s $NGINX_CONF /etc/nginx/sites-enabled/
    fi
    
    # 测试 Nginx 配置并重启
    if nginx -t; then
        systemctl restart nginx
        echo "Nginx 配置已更新并重启成功"
    else
        echo "Nginx 配置有误，请检查后重新运行脚本"
        exit 1
    fi
}

# 申请 SSL 证书并配置 HTTPS
configure_ssl() {
    read -p "请再次输入您的域名（例如：example.com）: " DOMAIN
    
    # 检查 80 端口是否开放（Let's Encrypt 需要）
    if ! nc -z localhost 80; then
        echo "错误：80 端口未开放，无法申请 SSL 证书"
        exit 1
    fi
    
    # 使用 Certbot 申请证书并自动配置 Nginx
    echo "正在申请 SSL 证书..."
    certbot --nginx -d $DOMAIN -d www.$DOMAIN --non-interactive --agree-tos --email admin@$DOMAIN
    
    # 配置证书自动续期
    echo "设置 SSL 证书自动续期..."
    if ! crontab -l | grep -q "certbot renew"; then
        (crontab -l 2>/dev/null; echo "0 3 * * 1 /usr/bin/certbot renew --quiet --renew-hook 'systemctl reload nginx'") | crontab -
    fi
    
    echo "SSL 配置完成。您的网站现在可以通过 HTTPS 访问。"
    echo "访问地址: https://$DOMAIN"
}

# 主函数
main() {
    echo "===== Nginx 自动配置与 SSL 证书申请工具 ====="
    install_packages
    configure_nginx
    configure_ssl
    echo "===== 配置完成 ====="
    echo "您的网站已配置完成，可通过 https://您的域名 访问"
}

# 运行主函数
main
