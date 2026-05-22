#!/usr/bin/env python3
import sys
import re

CONFIG_FILE = '/etc/cloudflared/config.yml'

action   = sys.argv[1]          # add | remove
hostname = sys.argv[2]
port     = sys.argv[3] if action == 'add' else None

with open(CONFIG_FILE, 'r') as f:
    content = f.read()

entry = f"- hostname: {hostname}\n  service: ssh://localhost:{port}\n"

if action == 'add':
    if hostname in content:
        print(f"  Entry for {hostname} already exists, skipping.")
    else:
        # Insert before the wildcard catch-alls
        insert_before = "- hostname: '*.nstsdc.org'"
        if insert_before in content:
            content = content.replace(insert_before, entry + insert_before, 1)
        else:
            content = content.replace("- service: http_status:404", entry + "- service: http_status:404", 1)
        with open(CONFIG_FILE, 'w') as f:
            f.write(content)
        print(f"  Added cloudflared entry for {hostname}")

elif action == 'remove':
    pattern = rf'- hostname: {re.escape(hostname)}\n  service: ssh://localhost:\d+\n'
    new_content = re.sub(pattern, '', content)
    if new_content != content:
        with open(CONFIG_FILE, 'w') as f:
            f.write(new_content)
        print(f"  Removed cloudflared entry for {hostname}")
    else:
        print(f"  No entry found for {hostname}, skipping.")
