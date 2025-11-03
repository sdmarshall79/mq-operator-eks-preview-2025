# Name

IBM&reg; MQ

# Introduction

## Summary

[IBM MQ](https://www.ibm.com/products/mq) is messaging middleware that simplifies and accelerates
the integration of diverse applications and business data across multiple platforms.
It uses message queues to facilitate the exchanges of information and offers
a single messaging solution for cloud, mobile, Internet of Things (IoT) and on-premises
environments.

The IBM MQ Operator for Amazon Elastic Kubernetes Service (Amazon EKS) provides
an easy way to manage the life cycle of IBM MQ queue managers.

IBM MQ is part of the [IBM Cloud Pak for Integration](https://www.ibm.com/cloud/cloud-pak-for-integration).

# Chart Details

This chart deploys an IBM MQ Operator Deployment. The QueueManager CRD will be deployed from this chart if and only if a version of it does not already exist in the cluster. The IBM MQ Operator needs to be installed by a cluster administrator.

## Prerequisites

* Helm v3
* Amazon EKS cluster version between 1.26 and 1.31 inclusive.  This preview chart has only been tested on EKS 1.31.
* If persistence is enabled you need to ensure a Storage Class is defined in your cluster.

### Resources Required

* The IBM MQ Operator deploys by default with 1 CPU core and 1 GB memory.  It has not been tested with fewer resources, but may still work.
* Each IBM MQ Queue Manager defaults to 1 CPU core and 1 GB memory, but can be run with fewer resources with lower performance
* The IBM Licensing Operator needs to be [installed separately](https://www.ibm.com/docs/en/cloud-paks/cp-integration/latest?topic=administration-deploying-license-service)

## Installation : Pre-Req Instructions

In order to secure the **validating WebHook** for the IBM MQ Operator, you must create a **Kubernetes TLS secret** in the namespace where the MQ Operator will be installed. This Kubernetes TLS secret must contain a **private key** and **public certificate**. The **Subject Alternative Name** (SAN) for the public certificate must include `ibm-mq-operator-webhook.<namespace>.svc` - where `<namespace>` is the namespace where the MQ Operator will be installed.

- The default expected name for this Kubernetes TLS secret is `ibm-mq-operator-service-cert`
- If you wish to use a different name, you must either update the value for `operator.webhook.secretName` in file `values.yaml` or use `--set operator.webhook.secretName=<your-secret-name>` when running the Helm install command

You are also required to provide the CA bundle which will be used to verify your public certificate. This should be in the format of a base64 encoded series of one-or-more PEM encoded certificates.
- You must either update the value for `operator.webhook.caBundle` in file `values.yaml` or use `--set operator.webhook.caBundle=LS0tLS1CR...` when running the Helm install command

## Installing the Chart

To install this chart, first complete the pre-req instructions, then clone this repository and issue the following command from within the `chart` directory:

```
helm install ibm-mq-operator --namespace <namespace> <--set arguments> .
```

See [Chart Configuration](#chart-configuration) section below for information regarding configuring your IBM MQ Operator installation.

## Upgrading the Chart

To upgrade to the latest version, clone this repository or pull the latest commits, read the **Important Notes** below, and then issue the following **Steps** from within the `chart` directory:

### Important Notes

When performing an upgrade, it is essential you pay attention to the following points:

- Ensure the installed MQ operator, and any Queue Managers, are running.
- Ensure the local git branch is uptodate, for example by running `git fetch`, `git pull`.
- Before updating the CRD, validate that a newer version of the CRD was not previously installed on the cluster.
- Compared with the first preview, there have been changes to the following values fields. If you changed or overrode any of these when installing or upgrading previously, you must specify the equivalent new fields when upgrading.
  - `operator.deployment.repository`
  - `operator.deployment.image`
- For all other values fields, you must specify the same fields and values specified on previous installs or upgrades. You may have previous set values by:
  - using `--set <field=value>`
  - using `--values <afile.yaml>`
  - changing the original `values.yaml` (This is not recommended.)

### Steps

1. Upgrade CRD

    ```
    kubectl apply --server-side --force-conflicts -f crds/queuemanagers.yaml
    ```
    > **Note**: you will only need `--force-conflicts` the first time the CRD is upgraded.

2. Upgrade Helm release

    a. Check the user-supplied values specified when performing the previous install or upgrade:

      ```
      helm get values ibm-mq-operator
      ```

    b. Upgrade the helm chart, specifying the same values:

      ```
      helm upgrade --reset-values ibm-mq-operator --namespace <namespace> <--set arguments> .
      ```

      > **Note**: `helm upgrade` has an alternative flag `--reset-then-reuse-values`. The flag's documented behavior is '_reset the values to the ones built into the chart, apply the last release's values and merge in any overrides from the command line via --set and -f._' This flag may reduce the likelihood of accidentally omittting previously specified values. However, the final state following upgrades using `--reset-then-reuse-values` is dependent on the initial state, so can vary for each upgrade, or for each environment.

## Uninstalling the Chart

To uninstall this chart, issue the following command:

```
helm uninstall ibm-mq-operator --namespace <namespace>
```

Due to [limitations](https://helm.sh/docs/chart_best_practices/custom_resource_definitions/) in Helm, the Custom Resource Definitions (CRDs) are not deleted when the operator is uninstalled via Helm. To clean up the CRD, issue the following command:

> **Important**: Deleting the QueueManager CRD will cause all IBM MQ queue managers to also be deleted.

```bash
kubectl delete crd/queuemanagers.mq.ibm.com
```

## <a name="chart-configuration"></a>Chart Configuration

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| operator.env | object | `{}` | Environment variables to pass to the IBM MQ Operator  (e.g. `{env1: "value1",env2: "value2"}`) |
| operator.webhook.secretName | string | `"ibm-mq-operator-service-cert"` | Name of the Kubernetes TLS secret to use to secure the validating WebHook for the IBM MQ Operator |
| operator.webhook.caBundle | string | `nil` | CA bundle in the format of a base64 encoded series of one-or-more PEM encoded certificates |
| operator.deployment.repository | string | `"cpopen/ibm-mq-operator"` | Remote repository for the IBM MQ Operator image |
| operator.deployment.sha | string | `"sha256:bbf4303fad5d4afa3f6b27cede050edc264e89e480f5f7e0f456eb1224fdc0d9"` | SHA value of the IBM MQ Operator image |
| operator.deployment.tag | string | `nil` | Tag value for the IBM MQ Operator image (`optional - ignored when a SHA value is provided`) |
| operator.deployment.pullPolicy | string | `"IfNotPresent"` | Image pull policy for the IBM MQ Operator (`"IfNotPresent"`/ `"Always"` / `"Never"`)) |
| operator.deployment.resources.requests.cpu | string | `"1"` | CPU requests setting for the IBM MQ Operator |
| operator.deployment.resources.requests.memory | string | `"1Gi"` | Memory requests setting for the IBM MQ Operator |
| operator.deployment.resources.limits.cpu | string | `"1"` | CPU limits setting for the IBM MQ Operator |
| operator.deployment.resources.limits.memory | string | `"1Gi"` | Memory limits setting for the IBM MQ Operator |
| operator.installMode | string | `"OwnNamespace"` | Install mode for the IBM MQ Operator to determine at what scope it operates (`"OwnNamespace"` / `"AllNamespaces"`) |
| operator.imagePullSecrets | list | `[]` | Image pull secrets for the IBM MQ Operator to allow pulling from authenticated registries (e.g. `["secret1","secret2"]`) |
| operand.repositories.integration | string | `"cp/ibm-mqadvanced-server-integration"` | Remote repository for the IBM MQ integration queue manager image |
| operand.repositories.production | string | `"cp/ibm-mqadvanced-server"` | Remote repository for the IBM MQ production queue manager image |
| operand.repositories.developer | string | `"ibm-messaging/mq"` | Remote repository for the IBM MQ developer queue manager image |
| privateRegistry | string | `""` | Private registry allowing pulling of IBM MQ Operator and Queue Manager images from an alternative private registry |

## Deploying an IBM MQ Queue Manager

The IBM MQ Operator deploys queue manager images that are pulled from a container registry that performs a license entitlement check. Follow [these instructions](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=upgrading-preparing-use-kubernetes-by-creating-pull-secret) to get an entitlement key and create a pull secret.

> **Note**: The entitlement key is not required if only IBM MQ Advanced for Developers (Non-Warranted) queue managers are going to be deployed.

To deploy a queue manager, see [Deploying and configuring queue managers using the IBM MQ Operator](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=configuring-deploying-queue-managers-using-mq-operator).  Queue managers can be installed by a namespace administrator.

**Important:** When deploying an IBM MQ queue manager on Amazon Elastic Kubernetes Service (Amazon EKS), all Red Hat OpenShift Container Platform features **MUST** be explicitly disabled as follows:

```
# QueueManager YAML snippet
...
spec:
  queueManager:
    ...
    route:
      enabled: false
    metrics:
      serviceMonitor:
        enabled: false
  web:
    ...
    route:
      enabled: false
```

## Upgrading an IBM MQ Queue Manager

To upgrade an installed and running queue manager, update the following field of the Queue Manager YAML:
- `spec.version`

For some upgrades, you may also need to update the license:
- `spec.license.license`

See [Current license versions](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=reference-licensing-api-references-mq-operator) for more details.

To upgrade, update the field(s) in the Queue Manager yaml by, for example, running: 

```
kubectl edit queuemanager <Queue Manager's metadata.name> -n <namespace>
```

## Storage

MQ is configured to use dynamic provisioning of ReadWriteOnce (RWO) Persistent Volumes (typically block storage) when using MQ Native HA or single instances.

MQ can optionally be configured to use dynamic provisioning of ReadWriteMany (RWX) Persistent Volumes, which use a shared filesystem, when using multi-instance queue managers.  In this case, MQ is affected by other limits applied to the file system (such as limiting the number of file locks in AWS EFS). See [testing statement](https://www.ibm.com/support/pages/testing-statement-ibm-mq-multi-instance-queue-manager-file-systems).

## Limitations

* Works only on the `amd64`, `s390x` & `ppc64le` CPU architectures.  All Nodes in the cluster must use the same CPU architecture.
* Do not edit the availability type of a QueueManager after initial creation
* Do not edit the storage settings of a QueueManager after initial creation
* The following alpha and beta APIs and features are used by the MQ operator:
  * `operator.ibm.com/v1alpha1` for installation of additional IBM common operators

## Documentation

* [IBM MQ Documentation](https://ibm.biz/BdPZqj)
* [License reference for mq.ibm.com/v1beta1](https://ibm.biz/Bdm9be)
