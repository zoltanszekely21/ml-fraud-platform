# KServe install notes

KServe is installed via Helm at platform bootstrap time. It requires:

- Knative Serving (separate install)
- cert-manager (separate install, for Knative webhook certificates)
- Istio (provides the gateway and the mTLS substrate)

Install order:
1. cert-manager
2. Istio (base + istiod)
3. Knative Serving
4. KServe

Bootstrap is run once per cluster, via the Argo CD `app-of-apps` pattern. The
manifests for the bootstrap apps are in `platform/k8s/bootstrap/` (out of
scope for the reference architecture; documented for completeness).

After install, the scoring-api InferenceService here works as-is.
