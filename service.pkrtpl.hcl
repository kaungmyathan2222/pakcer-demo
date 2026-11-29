[Unit]
Description=${service_name} (fake-service)
After=network-online.target
Wants=network-online.target

[Service]
# Per-instance config, written at boot by user-data. The leading - makes the
# file optional, so the baked defaults below work on their own. UPSTREAM_URIS
# belongs here, not in the image: it holds addresses the image cannot know.
EnvironmentFile=-/etc/${service_name}.env
Environment=NAME=${service_name}
Environment=MESSAGE=baked-by-packer
Environment=LISTEN_ADDR=0.0.0.0:9090
ExecStart=/opt/fake-service/fake-service
Restart=always
RestartSec=2
DynamicUser=yes
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes

[Install]
WantedBy=multi-user.target
