#!/bin/bash
set -euo pipefail

NAMESPACE_PREFIX="workshop"
DOMAIN="nstsdc.org"
IMAGE="registry.nstsdc.org:5000/workshop-box:latest"
SSH_HOST="nst-n1.$DOMAIN"

usage() {
    echo "Usage: $0 <command> [args]"
    echo "  create <csv>    Create boxes from CSV"
    echo "  destroy <csv>   Destroy boxes from CSV"
    echo "  destroy-all     Destroy all workshop boxes"
    echo "  status          List all boxes"
    exit 1
}

create_boxes() {
    local csv="$1"
    local creds="credentials-$(date +%Y%m%d-%H%M%S).csv"
    echo "username,password,ssh_command,web_url" > "$creds"

    while IFS= read -r line || [[ -n "$line" ]]; do
        username=$(echo "$line" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
        [[ -z "$username" || "$username" == "username" ]] && continue

        local ns="$NAMESPACE_PREFIX-$username"
        local password
        password=$(openssl rand -base64 12 | tr -d '+/=' | head -c 12)

        echo "→ Creating box for $username..."

        kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f - 2>/dev/null

        kubectl apply -n "$ns" -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: box
  namespace: $ns
spec:
  replicas: 1
  selector:
    matchLabels:
      app: box
  template:
    metadata:
      labels:
        app: box
    spec:
      containers:
        - name: box
          image: $IMAGE
          env:
            - name: BOX_USER
              value: "$username"
            - name: BOX_PASS
              value: "$password"
          ports:
            - containerPort: 22
            - containerPort: 80
            - containerPort: 443
          securityContext:
            privileged: true
---
apiVersion: v1
kind: Service
metadata:
  name: box-http
  namespace: $ns
spec:
  selector:
    app: box
  ports:
    - name: http
      port: 80
      targetPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: box-ssh
  namespace: $ns
spec:
  type: NodePort
  selector:
    app: box
  ports:
    - name: ssh
      port: 22
      targetPort: 22
---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: box-ingress
  namespace: $ns
spec:
  ingressClassName: traefik
  rules:
  - host: $username.$DOMAIN
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: box-http
            port:
              number: 80
EOF

        local ssh_port=""
        for i in $(seq 1 15); do
            ssh_port=$(kubectl get svc box-ssh -n "$ns" -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null || true)
            [[ -n "$ssh_port" ]] && break
            sleep 1
        done

        # Update cloudflared
        echo "  → Syncing cloudflared for $username.$DOMAIN..."
        sudo python3 /usr/local/bin/cloudflared-sync.py add "$username.$DOMAIN" "$ssh_port"

        local ssh_cmd="ssh $username@$SSH_HOST -p $ssh_port"
        echo "$username,$password,\"$ssh_cmd\",$username.$DOMAIN" >> "$creds"
        echo "  ✓ $username | SSH: $ssh_cmd | Web: http://$username.$DOMAIN"
    done < "$csv"

    echo "→ Restarting cloudflared..."
    sudo systemctl restart cloudflared

    echo ""
    echo "Credentials saved to: $creds"
}

destroy_boxes() {
    local csv="$1"
    while IFS= read -r line || [[ -n "$line" ]]; do
        username=$(echo "$line" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')
        [[ -z "$username" || "$username" == "username" ]] && continue
        echo "→ Destroying $username..."
        kubectl delete namespace "$NAMESPACE_PREFIX-$username" --ignore-not-found=true

        # Remove cloudflared entry
        sudo python3 "$CLOUDFLARED_SYNC" remove "$username.$DOMAIN"
    done < "$csv"

    echo "→ Restarting cloudflared..."
    sudo systemctl restart cloudflared

    echo "Done!"
}

destroy_all() {
    echo "Destroying all workshop boxes..."
    kubectl get namespaces -o name | grep "namespace/$NAMESPACE_PREFIX-" | while read -r ns; do
        echo "→ Deleting $ns..."
        kubectl delete "$ns" --ignore-not-found=true
    done
    echo "Done!"
}

status() {
    echo "Workshop boxes:"
    kubectl get namespaces --no-headers | awk '{print $1}' | grep "^$NAMESPACE_PREFIX-" | while read -r ns; do
        local username="${ns#$NAMESPACE_PREFIX-}"
        local pod_status
        pod_status=$(kubectl get pods -n "$ns" --no-headers 2>/dev/null | awk '{print $3}' | head -1 || echo "Unknown")
        local ssh_port
        ssh_port=$(kubectl get svc box-ssh -n "$ns" -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null || echo "?")
        echo "  $username | Status: $pod_status | SSH: $SSH_HOST:$ssh_port | Web: http://$username.$DOMAIN"
    done
}

[[ $# -lt 1 ]] && usage
case "$1" in
    create)      [[ -z "${2:-}" ]] && usage; create_boxes "$2" ;;
    destroy)     [[ -z "${2:-}" ]] && usage; destroy_boxes "$2" ;;
    destroy-all) destroy_all ;;
    status)      status ;;
    *)           usage ;;
esac
