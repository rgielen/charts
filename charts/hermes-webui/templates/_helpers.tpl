{{/*
Expand the name of the chart.
*/}}
{{- define "hermes-webui.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Fully qualified app name.
*/}}
{{- define "hermes-webui.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "hermes-webui.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "hermes-webui.labels" -}}
helm.sh/chart: {{ include "hermes-webui.chart" . }}
{{ include "hermes-webui.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "hermes-webui.selectorLabels" -}}
app.kubernetes.io/name: {{ include "hermes-webui.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "hermes-webui.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "hermes-webui.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "hermes-webui.image" -}}
{{- printf "%s:%s" .Values.image.repository (default .Chart.AppVersion .Values.image.tag) }}
{{- end }}

{{- define "hermes-webui.homeClaimName" -}}
{{- default (printf "%s-home" (include "hermes-webui.fullname" .)) .Values.persistence.home.existingClaim }}
{{- end }}

{{- define "hermes-webui.workspaceClaimName" -}}
{{- default (printf "%s-workspace" (include "hermes-webui.fullname" .)) .Values.persistence.workspace.existingClaim }}
{{- end }}

{{/*
What makes the Service reachable from outside the cluster, or nothing.
*/}}
{{- define "hermes-webui.exposedBy" -}}
{{- if .Values.ingress.enabled -}}
ingress.enabled
{{- else if .Values.httpRoute.enabled -}}
httpRoute.enabled
{{- else if ne .Values.service.type "ClusterIP" -}}
service.type={{ .Values.service.type }}
{{- end }}
{{- end }}

{{/*
"true" when some form of login is configured, as far as the values can tell.

What an existing Secret contains is invisible here, so naming one counts. So do
the two variables an operator may set through extraEnv: the password, taken from
a Secret of another shape, and the header a trusted login proxy sends.
*/}}
{{- define "hermes-webui.hasAuth" -}}
{{- $auth := .Values.webui.auth }}
{{- $found := or $auth.password $auth.existingSecret $auth.oidc.issuer }}
{{- range .Values.extraEnv }}
{{- if has .name (list "HERMES_WEBUI_PASSWORD" "HERMES_WEBUI_TRUSTED_AUTH_HEADER") }}
{{- $found = true }}
{{- end }}
{{- end }}
{{- if $found }}true{{ end }}
{{- end }}

{{/*
Refuse to render what would be insecure or would silently not work.
*/}}
{{- define "hermes-webui.validate" -}}
{{- $exposed := include "hermes-webui.exposedBy" . }}
{{- if and $exposed (not (include "hermes-webui.hasAuth" .)) }}
{{- fail (printf "hermes-webui: %s makes the WebUI reachable from outside the cluster, but no login is configured. Whoever opens the WebUI can run commands and read and write files in the pod, so without a login this would be remote code execution for everyone who finds it. Set webui.auth.password, webui.auth.existingSecret (a Secret with a HERMES_WEBUI_PASSWORD key) or webui.auth.oidc." $exposed) }}
{{- end }}
{{- $oidc := .Values.webui.auth.oidc }}
{{- if or $oidc.issuer $oidc.clientId $oidc.clientSecret $oidc.allowClaim $oidc.allowValues }}
{{- if not (and $oidc.issuer $oidc.clientId $oidc.allowClaim $oidc.allowValues) }}
{{- fail "hermes-webui: webui.auth.oidc is incomplete. The WebUI switches OIDC on only when issuer, clientId, allowClaim and allowValues are all set, and otherwise starts without it -- and, with no password either, without any login at all." }}
{{- end }}
{{- end }}
{{- $proxy := .Values.webui.proxy }}
{{- if and $proxy.loginRateLimitPerClient (not (and $proxy.trustForwardedFor $proxy.trustedProxyCidrs)) }}
{{- fail "hermes-webui: webui.proxy.loginRateLimitPerClient has no effect without webui.proxy.trustForwardedFor=true and the proxy's address in webui.proxy.trustedProxyCidrs. The WebUI would keep counting failed logins of all users together." }}
{{- end }}
{{- if and .Values.webui.gateway.chat (not .Values.webui.gateway.url) }}
{{- fail "hermes-webui: webui.gateway.chat needs webui.gateway.url. Without it the WebUI sends chats to 127.0.0.1:8642 in its own pod, where nothing listens." }}
{{- end }}
{{- end }}

{{/*
Add key/value to a dict, skipping nil and empty values.

Empty is not the same as absent for this application: an OIDC variable that is
set but empty overrides what config.yaml says, while an absent one leaves it
alone. Numbers go through int64 because Helm reads them as floats, and
toString would write 2592000 as 2.592e+06.

Usage: {{- include "hermes-webui.put" (list $dict "KEY" $value) }}
*/}}
{{- define "hermes-webui.put" -}}
{{- $dict := index . 0 }}
{{- $key := index . 1 }}
{{- $value := index . 2 }}
{{- if kindIs "float64" $value }}
{{- $value = int64 $value }}
{{- end }}
{{- if not (kindIs "invalid" $value) }}
{{- $rendered := toString $value }}
{{- if ne $rendered "" }}
{{- $_ := set $dict $key $rendered }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Non-sensitive environment, as `key: "value"` lines for a ConfigMap.
*/}}
{{- define "hermes-webui.plainEnv" -}}
{{- $w := .Values.webui }}
{{- $d := dict }}
{{- $_ := set $d "HERMES_WEBUI_HOST" "0.0.0.0" }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_PORT" $w.port) }}
{{- include "hermes-webui.put" (list $d "HERMES_HOME" $w.hermesHome) }}
{{- /* Required by the entrypoint. Left to itself it falls back to /app/data, an
       emptyDir here, and every session would be gone with the pod. */ -}}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_STATE_DIR" (printf "%s/webui" $w.hermesHome)) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_DEFAULT_WORKSPACE" $w.workspace) }}
{{- /* Not values of their own: the entrypoint compares them with the user it
       runs as and exits on a mismatch. */ -}}
{{- include "hermes-webui.put" (list $d "WANTED_UID" .Values.podSecurityContext.runAsUser) }}
{{- include "hermes-webui.put" (list $d "WANTED_GID" .Values.podSecurityContext.runAsGroup) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_SHUTDOWN_DRAIN_SECONDS" $w.shutdownDrainSeconds) }}

{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_SESSION_TTL" $w.auth.sessionTtlSeconds) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_COOKIE_NAME" $w.auth.cookieName) }}
{{- if not (kindIs "string" $w.auth.secureCookie) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_SECURE" (ternary "1" "0" $w.auth.secureCookie)) }}
{{- end }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_ISSUER" $w.auth.oidc.issuer) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_CLIENT_ID" $w.auth.oidc.clientId) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_ALLOW_CLAIM" $w.auth.oidc.allowClaim) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_ALLOW_VALUES" (join "," $w.auth.oidc.allowValues)) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_REDIRECT_URI" $w.auth.oidc.redirectUri) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_SCOPES" (join " " $w.auth.oidc.scopes)) }}

{{- if $w.proxy.trustForwardedFor }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_TRUST_FORWARDED_FOR" "1") }}
{{- end }}
{{- if $w.proxy.trustForwardedProto }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_TRUST_FORWARDED_PROTO" "1") }}
{{- end }}
{{- if $w.proxy.trustForwardedHost }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_TRUST_FORWARDED_HOST" "1") }}
{{- end }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_TRUSTED_PROXY_CIDRS" (join "," $w.proxy.trustedProxyCidrs)) }}
{{- if $w.proxy.loginRateLimitPerClient }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_LOGIN_RATE_LIMIT_PER_CLIENT" "1") }}
{{- end }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_ALLOWED_ORIGINS" (join "," $w.proxy.allowedOrigins)) }}
{{- if $w.proxy.sseChunked }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_SSE_CHUNKED" "1") }}
{{- end }}

{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_GATEWAY_BASE_URL" $w.gateway.url) }}
{{- if $w.gateway.chat }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_CHAT_BACKEND" "gateway") }}
{{- end }}
{{- if $w.gateway.useRunsApi }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_GATEWAY_USE_RUNS_API" "true") }}
{{- end }}

{{- toYaml $d }}
{{- end }}

{{/*
Sensitive environment, as `key: "value"` lines for a Secret's stringData.
*/}}
{{- define "hermes-webui.secretEnv" -}}
{{- $w := .Values.webui }}
{{- $d := dict }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_PASSWORD" $w.auth.password) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_OIDC_CLIENT_SECRET" $w.auth.oidc.clientSecret) }}
{{- include "hermes-webui.put" (list $d "HERMES_WEBUI_GATEWAY_API_KEY" $w.gateway.apiKey) }}
{{- /* An empty dict renders as "{}", which is not empty -- callers test this
       output to decide whether to create a Secret at all. */ -}}
{{- if $d }}{{ toYaml $d }}{{ end }}
{{- end }}

{{/*
A PersistentVolumeClaim. Usage:
{{- include "hermes-webui.pvc" (dict "root" $ "name" $name "spec" $spec) }}
*/}}
{{- define "hermes-webui.pvc" -}}
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: {{ .name }}
  labels:
    {{- include "hermes-webui.labels" .root | nindent 4 }}
  {{- with .spec.annotations }}
  annotations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
spec:
  accessModes:
    {{- toYaml .spec.accessModes | nindent 4 }}
  resources:
    requests:
      storage: {{ .spec.size | quote }}
  {{- with .spec.storageClass }}
  storageClassName: {{ . | quote }}
  {{- end }}
{{- end }}
