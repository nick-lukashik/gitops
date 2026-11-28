# Checks of the repo. CI runs "make verify" on every PR; locally only Docker is needed.
# Tool images are pinned by digest in scripts/lib.sh.
SHELL := bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := verify

.PHONY: verify render static secrets placeholders domain destinations kustomize helm images apps netpol kubeconform rules alertmanager alloy rabbitmq shell clean

verify: static render images apps netpol kubeconform rules alertmanager alloy rabbitmq ## all checks

static: secrets placeholders domain destinations shell ## checks on files in git

render: kustomize helm ## render manifests into .cache/render

secrets: ## no plain Secret with data
	scripts/check-plain-secrets.sh

placeholders: ## no unsealed SealedSecret or placeholder digest (ALLOW_PLACEHOLDERS=1 on a rollout branch)
	scripts/check-placeholders.sh

domain: ## the domain only in components/settings/settings.yaml
	scripts/check-domain.sh

destinations: ## every Application goes to a destination of its AppProject
	scripts/check-destinations.sh

shell: ## shellcheck and actionlint
	scripts/check-shell.sh

kustomize: ## kustomize build of every kustomization
	scripts/render-kustomize.sh

helm: ## helm template of every Helm Application and the K3s Traefik values
	scripts/render-helm.sh

images: kustomize ## apps/*/prod images only by digest
	scripts/check-images.sh

apps: kustomize ## apps/*/prod follow the service contract: service + api or web
	scripts/check-apps.sh

netpol: render ## prod deny both ways, egress rules of every apps/*/prod, monitoring allow-lists (Loki)
	scripts/check-netpol.sh

kubeconform: render ## kubeconform -strict with CRD schemas
	scripts/check-kubeconform.sh

rules: ## promtool check and unit tests of PrometheusRules
	scripts/check-rules.sh

alertmanager: helm ## amtool check-config of the rendered Alertmanager config
	scripts/check-alertmanager.sh

alloy: ## Alloy syntax and masking test
	scripts/check-alloy.sh

rabbitmq: kustomize ## the rendered RabbitMQ definitions on a real broker, with what the services declare
	scripts/check-rabbitmq.sh

clean: ## remove rendered output (keeps the chart and schema cache)
	rm -rf .cache/render .cache/rules .cache/alertmanager .cache/alloy .cache/netpol .cache/rabbitmq
