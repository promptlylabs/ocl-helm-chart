{{- define "ocl.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 40 | trimSuffix "-" }}
{{- end }}

{{- /* Prefix of every object name. The release name alone when it already contains the chart name. */ -}}
{{- define "ocl.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 40 | trimSuffix "-" }}
{{- else }}
{{- $name := include "ocl.name" . }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 40 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 40 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "ocl.labels" -}}
app.kubernetes.io/part-of: {{ include "ocl.name" . }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: "{{ .Chart.Name }}-{{ .Chart.Version }}"
{{- end }}

{{- /* Labels shared by every pod of a release. */ -}}
{{- define "ocl.releaseSelectorLabels" -}}
app.kubernetes.io/name: {{ include "ocl.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- /* Selector labels of one component. Call with dict "root" $ "component" <name>. */ -}}
{{- define "ocl.selectorLabels" -}}
{{ include "ocl.releaseSelectorLabels" .root }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{- /*
"true" when KEDA owns the replica count of a component, empty otherwise.
Call with dict "root" $ "component" <name>.
*/ -}}
{{- define "ocl.kedaScaled" -}}
{{- if and .root.Values.keda.enabled (not (has .component .root.Values.keda.disabledWorkloads)) }}true{{ end }}
{{- end }}

{{- /* Image reference. Call with dict "root" $ "image" .Values.images.<x>. */ -}}
{{- define "ocl.image" -}}
{{- if .root.Values.imageRegistry }}{{ .root.Values.imageRegistry }}/{{ end }}{{ .image.repository }}:{{ .image.tag }}
{{- end }}

{{- /*
Every container drops all capabilities. The argument is the list of capabilities to add back.
readOnlyRootFilesystem is not set: the workers write /temp, oclweb2 writes env-config.js at start and
none of the four images is built for it.
*/ -}}
{{- define "ocl.containerSecurityContext" -}}
allowPrivilegeEscalation: false
capabilities:
  drop: ["ALL"]
  {{- with . }}
  add: {{ toJson . }}
  {{- end }}
seccompProfile:
  type: RuntimeDefault
{{- end }}

{{- /*
Annotations of every workload. The kube-score checks are skipped on purpose: see
ocl.containerSecurityContext for the root filesystem; every workload is a single replica
(Elasticsearch, Redis and beat cannot simply be replicated), where a PodDisruptionBudget would
only block node drains.
*/ -}}
{{- define "ocl.workloadAnnotations" -}}
kube-score/ignore: container-security-context-readonlyrootfilesystem,deployment-has-poddisruptionbudget,statefulset-has-poddisruptionbudget
{{- end }}

{{- /* api.gunicornWorkers as an integer, empty when unset. Fails unless it is an integer >= 1. */ -}}
{{- define "ocl.gunicornWorkers" -}}
{{- $w := .Values.api.gunicornWorkers }}
{{- if not (or (kindIs "invalid" $w) (eq (toString $w) "")) }}
{{- if or (not (or (kindIs "float64" $w) (kindIs "int64" $w) (kindIs "int" $w))) (ne (float64 (int64 $w)) (float64 $w)) (lt (int64 $w) 1) }}
{{- fail (printf "api.gunicornWorkers must be an integer >= 1, got %v" $w) }}
{{- end }}
{{- int64 $w }}
{{- end }}
{{- end }}

{{- /* Redis connection env: the in-cluster StatefulSet, or externalRedis. */ -}}
{{- define "ocl.redisEnv" -}}
{{- if .Values.redis.enabled -}}
- name: REDIS_HOST
  value: {{ include "ocl.fullname" . }}-redis
- name: REDIS_PORT
  value: "6379"
{{- else -}}
- name: REDIS_HOST
  value: {{ required "externalRedis.host is required when redis.enabled=false" .Values.externalRedis.host | quote }}
- name: REDIS_PORT
  value: {{ .Values.externalRedis.port | quote }}
{{- if .Values.externalRedis.existingSecret }}
- name: REDIS_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ .Values.externalRedis.existingSecret }}
      key: {{ .Values.externalRedis.passwordKey }}
{{- end }}
{{- end }}
{{- end }}

{{- /* Elasticsearch connection env: the in-cluster StatefulSet, or externalElasticsearch. */ -}}
{{- define "ocl.elasticsearchEnv" -}}
{{- if .Values.elasticsearch.enabled -}}
- name: ES_HOSTS
  value: {{ include "ocl.fullname" . }}-elasticsearch:9200
- name: ES_SCHEME
  value: http
{{- else -}}
{{- $es := .Values.externalElasticsearch }}
{{- if not $es.hosts }}
{{- fail "externalElasticsearch.hosts is required when elasticsearch.enabled=false" }}
{{- end }}
{{- range $es.hosts }}
{{- if not (regexMatch "^[^/:]+:[0-9]+$" .) }}
{{- fail (printf "externalElasticsearch.hosts entries must be host:port, got %q" .) }}
{{- end }}
{{- end -}}
- name: ES_HOSTS
  value: {{ join "," $es.hosts | quote }}
- name: ES_SCHEME
  value: {{ $es.scheme | quote }}
- name: ES_VERIFY_CERTS
  value: {{ $es.verifyCerts | quote }}
{{- if $es.existingSecret }}
- name: ES_USER
  valueFrom:
    secretKeyRef:
      name: {{ $es.existingSecret }}
      key: {{ $es.usernameKey }}
- name: ES_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ $es.existingSecret }}
      key: {{ $es.passwordKey }}
{{- end }}
{{- end }}
{{- end }}

{{- /* Env shared by every oclapi2 process. Mirrors upstream's docker-compose.yml. */ -}}
{{- define "ocl.pythonEnv" -}}
{{- $fullname := include "ocl.fullname" . -}}
- name: ENVIRONMENT
  value: {{ .Values.environment | quote }}
- name: DEBUG
  value: "FALSE"
- name: DB_HOST
  value: {{ .Values.database.host | quote }}
- name: DB_PORT
  value: {{ .Values.database.port | quote }}
- name: DB
  value: {{ .Values.database.name | quote }}
- name: DB_USER
  value: {{ .Values.database.user | quote }}
- name: DB_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ .Values.database.passwordSecret.name }}
      key: {{ .Values.database.passwordSecret.key }}
{{ include "ocl.redisEnv" . }}
{{ include "ocl.elasticsearchEnv" . }}
- name: API_BASE_URL
  value: https://{{ .Values.hosts.api }}
- name: API_INTERNAL_BASE_URL
  value: http://{{ $fullname }}-api:8000
- name: WEB_URL
  value: https://{{ .Values.hosts.web }}
- name: SERVICE_NAME
  value: oclapi2
- name: NO_LM
  value: {{ ternary "FALSE" "TRUE" .Values.semanticSearch.enabled | quote }}
- name: NO_ENCODER
  value: {{ ternary "FALSE" "TRUE" .Values.semanticSearch.enabled | quote }}
{{- with .Values.extraEnv }}
{{ toYaml . }}
{{- end }}
{{- end }}
