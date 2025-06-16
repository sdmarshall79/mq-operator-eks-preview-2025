# Configuring Ingress to connect to a queue manager IBM MQ Console and REST APIs for AWS EKS deployments

## Before you begin

This procedure is only for Queue Managers deployed with the IBM MQ Operator on AWS EKS.

**Important:** An `Ingress` is a Kubernetes resource type that can be used to provide external access to a `Service` on a system by routing `HTTP`/`HTTPS` traffic. A queue manager has one `Service` for the IBM MQ Console/REST APIs, and another for queue manager metrics. Instructions on this page describe how to set up an `Ingress` to access the IBM MQ Console/REST APIs Services from outside of an AWS EKS cluster.

This document does not cover creating mutual TLS connections from a client application to a queue manager. This is achieved using a `LoadBalancer`. For more information on configuring this, please refer to [Configuring a LoadBalancer to make a mutual TLS connection to a queue manager on an AWS EKS cluster from your laptop](LoadBalancer_for_mutual_TLS_client_connections.md).

## Prerequisites

- [Install the IBM MQ Operator](../chart/README.md) in the namespace in which you intend to deploy your queue managers.
- Deploy a queue manager in your AWS EKS cluster using the IBM MQ Operator. ([Deploying and configuring queue managers using the IBM MQ Operator](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=configuring-deploying-queue-managers-using-mq-operator)). This queue manager must be configured with the following:
  - `spec.web.enabled` set to `true` to enable the IBM MQ Console and REST APIs
  - Explicitly set the following values to **`false`** as these are RedHat OpenShift specific features that are enabled by default. They must be disabled explicitly on AWS EKS to deploy queue managers:
    - `spec.web.route.enabled`
    - `spec.queueManager.route.enabled`
    - `spec.queueManager.metrics.serviceMonitor.enabled`
  - Credentials to access the IBM MQ Console/REST APIs. An example of configuring credentials to access the IBM MQ Console is found in [Configuring the IBM MQ Console with a basic registry using the IBM MQ Operator](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=dcqmumo-configuring-mq-console-basic-registry-using-mq-operator). For more information on configuring credentails for the IBM MQ Console and REST APIs, please refer to [IBM MQ Console and REST API security](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=securing-mq-console-rest-api-security).
- Install the [AWS Load Balancer Controller](https://docs.aws.amazon.com/eks/latest/userguide/aws-load-balancer-controller.html) (ALB) onto your EKS cluster.
- OpenSSL command line tool
- curl command line tool
- To avoid having to specify the namespace in all commands, set your namespace to the one in which you have deployed the IBM MQ Operator, for example by running:
  ```
  kubectl config set-context --current --namespace=OPERATOR_NAMESPACE
  ```

## Procedure

1. Create certificates and import them to [AWS Certificate Manager (ACM)](https://aws.amazon.com/certificate-manager/).<br>
  Note: The `CN` for the `CA` and cert must be Fully Qualified Domain Names (FDQNs) (e.g. example.com). If you have a valid certificate in ACM that meets this requirement, you can use this and proceed to step 2.

    a. Create a private key to use for your internal certificate authority
    ```
    openssl genpkey -algorithm rsa -pkeyopt rsa_keygen_bits:4096 -out ca.key
    ```
    - A private key for the internal certificate authority is created in a file called `ca.key`.
    - This file should be kept safe and secret — it will be used to sign certificates for your internal certificate authority.

    b. Issue a self-signed certificate for your internal certificate authority
    ```
    openssl req -x509 -new -nodes -key ca.key -sha512 -days 30 -subj "/CN=example-selfsigned-ca.com" -out ca.crt
    ```
    - Note that the `CN` must be a FQDN.
    - The `-days` specifies the number of days that the root CA certificate will be valid.
    - A certificate is created in a file called `ca.crt`. This certificate contains the public information about the internal certificate authority, and is freely shareable.

    c. Create a private key and certificate signing request for a queue manager
    ```
    openssl req -new -nodes -out example-qm.csr -newkey rsa:4096 -keyout example-qm.key -subj '/CN=example-qm.com'
    ```
    - Note that the `CN` must be a FQDN.
    - A private key is created in a file called `example-qm.key`, and a certificate signing request is created in a file called `example-qm.csr`
        
    d. Sign the certificate with your internal certificate authority
    ```
    openssl x509 -req -in example-qm.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out example-qm.crt -days 7 -sha512
    ```
    - The `-days` specifies the number of days that the certificate will be valid.
    - A signed certificate is created in a file called `example-qm.crt`

    e. Import the created certificates to ACM
    ```
    aws acm import-certificate --certificate fileb://example-qm.crt --certificate-chain fileb://ca.crt --private-key fileb://example-qm.key
    ```
    - This command will return an output including the imported certificate's `CertificateArn` that will be used in the `Ingress` created in the next step:
      ```
      {
        "CertificateArn": "arn:aws:acm:us-west-2:xxxxx:certificate/xxxxxxx"
      }
      ```

2. Create an `Ingress` to facilitate your connection to the IBM MQ Console and REST APIs via `HTTPS`.<br>
    a. Create a new `Ingress` using the following `YAML` in the same namespace as your queue manager is deployed. Create a file containing the following `YAML`, for example named `ingress.yaml`, setting the values:
     - `INGRESS_NAME` to a unique name for the `Ingress`
     - `CERTIFICATE_ARN` to the `ARN` of a certificate stored in AWS Certificate Manager.
        - If you completed step 1, this is the value returned after running the final command in that step
        - The value is the complete string of the form `arn:aws:acm:us-west-2:xxxxx:certificate/xxxxxxx`
        - For more information please refer to [View AWS Certificate Manager certificate details](https://docs.aws.amazon.com/acm/latest/userguide/gs-acm-describe.html)
     - `QUEUE_MANAGER_SERVICE` to the queue manager `Service` of your queue manager.<br>
       This will be in the form `<QUEUE_MANAGER_NAME>-ibm-mq` and can be found by running:
       ```
       kubectl get service -n <QUEUE_MANAGER_NAMESPACE>
       ```
    ```
    apiVersion: networking.k8s.io/v1
    kind: Ingress
    metadata:
      name: <INGRESS_NAME>
      annotations:
        alb.ingress.kubernetes.io/scheme: internet-facing
        alb.ingress.kubernetes.io/target-type: ip
        alb.ingress.kubernetes.io/healthcheck-path: /actuator/health/liveness
        alb.ingress.kubernetes.io/listen-ports: '[{"HTTPS":443}]'
        alb.ingress.kubernetes.io/certificate-arn: <CERTIFICATE_ARN>
        alb.ingress.kubernetes.io/backend-protocol: HTTPS
    spec:
      ingressClassName: alb
      rules:
        - http:
            paths:
              - path: /
                pathType: Prefix
                backend:
                  service:
                    name: <QUEUE_MANAGER_SERVICE>
                    port:
                      number: 9443
    ```

    The `Ingress` is exposing the queue manager's IBM MQ Console and REST APIs on port 9443.

    b. Apply the `Ingress` `YAML` configuration, for example with:
    ```
    kubectl apply -f ingress.yaml
    ```
  
    c. Verify the `Ingress` has been created:
    ```
    kubectl get ingress <INGRESS_NAME> -n <QUEUE_MANAGER_NAMESPACE>
    ```

    d. The Amazon Load Balancer Controller will take several minutes to provision and register its targets. Once your `Ingress` is ready, you will see the status reported as `active` when running:
    ```
    aws elbv2 describe-load-balancers --query 'LoadBalancers[*].[LoadBalancerName,State.Code]' --output text
    ```

    Note that if you have issues with the `Ingress`, including it not getting an `Address`, view the Load Balancer Controller pod log, for example by running:
      ```
      kubectl logs aws-load-balancer-controller-xxxxxxxxxx-yyyyy -n kube-system
      ```

3. Access the IBM MQ Console or REST APIs via your `Ingress`<br>
    a. Retrieve the `Ingress` `Address`
    ```
    kubectl get ingress -n <QUEUE_MANAGER_NAMESPACE> <INGRESS_NAME> -o jsonpath="{.status.loadBalancer.ingress[*].hostname}{'\n'}"
    ```

    b. Access the IBM MQ Console<br>
    In a browser, access the IBM MQ Console by going to `https://<hostname from previous step>`
    
    c. Access the REST APIs<br>
    Use the `Address` to interact with the REST APIs for your queue manager using your credentials, for example by running:
    ```
    curl -k -X GET -u <USERNAME>:<PASSWORD> https://<INGRESS_ADDRESS>/ibmmq/rest/v1/admin/qmgr/<QM_NAME>
    ```
  
    For more information on using the REST APIs, please refer to [Getting started with the messaging REST API](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=api-getting-started-messaging-rest)
    