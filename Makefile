SHELL := /bin/bash

KIND_CLUSTER ?= istio-lab

.PHONY: kind-up kind-down istio deploy port-forward allowlist-local test-allowed test-denied

kind-up:
	@echo "==> Creating kind cluster '$(KIND_CLUSTER)' (if not exists)"
	@if ! kind get clusters | grep -q "^$(KIND_CLUSTER)$$"; then \
	  kind create cluster --name $(KIND_CLUSTER); \
	else echo "kind cluster exists"; fi

kind-down:
	@echo "==> Deleting kind cluster '$(KIND_CLUSTER)'"
	-kind delete cluster --name $(KIND_CLUSTER)

istio:
	@echo "==> Installing Istio (demo profile)"
	istioctl install -y --set profile=demo
	kubectl label namespace default istio-injection=enabled --overwrite
	@echo "==> Istio ingress svc:"
	kubectl -n istio-system get svc istio-ingressgateway

deploy:
	@echo "==> Deploying demo namespace, app, service, gateway, virtualservice, and clients"
	kubectl apply -k .
	@echo "==> Waiting for pods"
	kubectl -n ml-demo wait --for=condition=Ready pod -l app=model --timeout=120s || true
	kubectl -n ml-demo wait --for=condition=Ready pod/client-allowed --timeout=120s || true
	kubectl -n ml-demo wait --for=condition=Ready pod/client-denied --timeout=120s || true
	@echo "==> Current pods:"
	kubectl -n ml-demo get pod -o wide
	@echo "==> You can now: make port-forward"

port-forward:
	@echo "==> Port-forwarding istio ingress to localhost:8080"
	kubectl -n istio-system port-forward svc/istio-ingressgateway 8080:80

allowlist-local:
	@echo "==> Generating and applying AuthorizationPolicy for local track (client-allowed pod IP)"
	./scripts/generate-authz.sh auto

test-allowed:
	@echo "==> Testing from allowed client pod"
	kubectl -n ml-demo exec client-allowed -- \
	  curl -s -i -H 'Host: model.localtest.me' http://istio-ingressgateway.istio-system.svc.cluster.local/v1/predict

test-denied:
	@echo "==> Testing from denied client pod"
	kubectl -n ml-demo exec client-denied -- \
	  curl -s -i -H 'Host: model.localtest.me' http://istio-ingressgateway.istio-system.svc.cluster.local/v1/predict
