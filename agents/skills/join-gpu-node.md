# Skill: join a GPU machine to a private-nodes cluster

For clusters created from `example/vcluster-template-gpu-manual-nodes.yaml` (private nodes, VPN).

1. Get the cluster kubeconfig: `vcluster connect <cluster> --driver platform --project <p> --print > kubeconfig`.
2. Mint the join command (prints the Platform-proxied join URL, no UI needed):
   `KUBECONFIG=kubeconfig vcluster token create`
3. On the machine (SSH): set a unique hostname (`sf-<ip-with-dashes>` for Shadeform boxes), add it
   to `/etc/hosts`, then run the printed `curl ... | sh -` line as root.
4. If the box ran a kubelet before (a previous cluster), reset first: `kubeadm reset -f`, stop
   `kubelet` and `vcluster-vpn`, remove `/etc/kubernetes /etc/vcluster /etc/vcluster-vpn
   /var/lib/kubelet/pki /var/lib/kubelet/kubeconfig /etc/cni/net.d /var/lib/cni`, delete `cni0`
   and `flannel.1`, then join.
5. Do not install the GPU Operator on the node: the Stack owns it and a second install fails on
   a CRD conflict. The Stack's `gpuready` gate waits for the GPU to be allocatable.

Observed: node Ready about 15 s after join; whole GPU Stack Healthy about 13 minutes later.
