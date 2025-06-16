{{/*
IBM MQ Operator Image
*/}}
{{- define "ibm-mq-operator.image" -}}
{{- if .Values.operator.deployment.sha -}}
{{ .Values.operator.deployment.repository }}/{{ .Values.operator.deployment.image }}@{{ .Values.operator.deployment.sha }}
{{- else if .Values.operator.deployment.tag -}}
{{ .Values.operator.deployment.repository }}/{{ .Values.operator.deployment.image }}:{{ .Values.operator.deployment.tag }}
{{- end -}}
{{- end -}}
