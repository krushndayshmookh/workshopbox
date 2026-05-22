# WorkshopBox

## Quick start guide

```sh
chmod +x workshop.sh

# Create all boxes
./workshop.sh create users.csv

# Check status
./workshop.sh status

# Destroy specific users
./workshop.sh destroy users.csv

# Nuke everything
./workshop.sh destroy-all
```

## Docker image on registry

```sh
docker build -t registry.nstsdc.org:5000/workshop-box:latest .
docker push registry.nstsdc.org:5000/workshop-box:latest
```
