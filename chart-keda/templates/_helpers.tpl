{{- define "hello-world-keda.name" -}}
{{- .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "hello-world-keda.fullname" -}}
{{- if .Values.fullnameOverride -}}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- $name := default .Chart.Name .Values.nameOverride -}}
{{- $name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "hello-world-keda.selectorLabels" -}}
app: {{ include "hello-world-keda.fullname" . }}
{{- end -}}

{{- define "hello-world-keda.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
selectorLabels bleiben bewusst nur "app": spec.selector eines Deployments ist
unveraenderlich, jede Aenderung dort wuerde ein helm upgrade scheitern lassen.
NEU: die Standard-Labels (app.kubernetes.io/*, helm.sh/chart) stehen daher nur
in labels, nicht im Selector.
*/}}
{{- define "hello-world-keda.labels" -}}
{{ include "hello-world-keda.selectorLabels" . }}
app.kubernetes.io/name: {{ include "hello-world-keda.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ include "hello-world-keda.chart" . }}
{{- end -}}
