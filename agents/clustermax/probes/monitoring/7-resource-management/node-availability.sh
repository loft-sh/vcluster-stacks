#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.7-resource-management.node-availability
exec "$(dirname "${BASH_SOURCE[0]}")/../1-cluster-overview/node-health.sh" | sed "s/monitoring.1-cluster-overview.node-health/$id/"
