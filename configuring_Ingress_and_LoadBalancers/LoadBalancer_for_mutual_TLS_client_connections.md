# Configuring a LoadBalancer to connect to a queue manager with mutual TLS from a client application on your laptop for AWS EKS deployments

## Before you begin

This procedure is only for Queue Managers deployed with the IBM MQ Operator on AWS EKS.

A `LoadBalancer` is a type of Kubernetes `Service` that can be used to provide external access to a `Service` on a system by routing `TCP` traffic.

Instructions on this page describe how to set up a `LoadBalancer` to enable a mutual TLS connection from your laptop, to a queue manager on an AWS EKS cluster. These instructions also provide steps to configure a queue manager for mutual TLS, to demonstrate the `LoadBalancer` is working.

This document does not cover configuring access to a queue manager's IBM MQ Console, REST APIs, or metrics from outside of a cluster. This is achieved using a Kubernetes `Ingress`. For information on configuring this, please refer to [Configuring Ingress to connect to a queue manager from outside an AWS EKS cluster](Ingress_for_IBM_MQ_Console_and_REST_APIs.md).


## Prerequisites

- [Install the IBM MQ Operator](../chart/README.md) in the namespace in which you intend to deploy your queue managers.
- Install the [AWS Load Balancer Controller](https://docs.aws.amazon.com/eks/latest/userguide/aws-load-balancer-controller.html) onto your EKS cluster.
- Install the IBM MQ client to validate that your `LoadBalancer` is working correctly. For this, you need the `amqsputc` and `amqsgetc` commands, which can be installed as part of the IBM MQ client:
  - For Windows and Linux®: Install the IBM MQ redistributable client for your operating system: https://ibm.biz/mq94redistclients
  - For Mac: Download and set up the IBM MQ MacOS Toolkit: https://developer.ibm.com/tutorials/mq-macos-dev/
- Follow the instructions in [Creating a self-signed PKI using OpenSSL](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=manager-creating-self-signed-pki-using-openssl) in the current directory.
  - Note that the instructions in this page will continue to use the Kubernetes Secret and file names specified in the linked page for creating the self-signed `PKI`.
  - These instructions should be completed in the same namespace in which you have deployed the IBM MQ Operator.
  - Ensure you complete all steps to create the certificate for your queue manager, and for the local application
- To avoid having to specify the namespace in all commands, set your namespace to the one in which you have deployed the IBM MQ Operator, for example by running:
  ```
  kubectl config set-context --current --namespace=OPERATOR_NAMESPACE
  ```

## Procedure

1. Create a `ConfigMap` containing `MQSC` commands and an `INI` file.<br>
  Create a `ConfigMap` containing the `MQSC` commands to create a new queue and a `SVRCONN` channel, and to add a channel authentication record that allows access to the channel.<br>
  Ensure you are in the namespace in which you created your Secret `example-qm-tls` when creating a self-signed PKI using OpenSSL ([Prerequisite](#prerequisites)), then create a file containing the following `YAML`, for example named `configmap.yaml`.
    ```
    apiVersion: v1
    kind: ConfigMap
    metadata:
      name: example-tls-configmap
    data:
      example-tls.mqsc: |
        DEFINE CHANNEL('MTLS.SVRCONN') CHLTYPE(SVRCONN) SSLCAUTH  (REQUIRED)   SSLCIPH('ANY_TLS13_OR_HIGHER') REPLACE
        SET CHLAUTH('MTLS.SVRCONN') TYPE(SSLPEERMAP) SSLPEER('CN=*')   USERSRC  (NOACCESS) ACTION(REPLACE)
        SET CHLAUTH('MTLS.SVRCONN') TYPE(SSLPEERMAP) SSLPEER    ('CN=example-app1') USERSRC(MAP) MCAUSER('app1') ACTION(REPLACE)
        SET AUTHREC PRINCIPAL('app1') OBJTYPE(QMGR) AUTHADD(CONNECT,INQ)
        DEFINE QLOCAL('EXAMPLE.QUEUE') REPLACE 
        SET AUTHREC PROFILE('EXAMPLE.QUEUE') PRINCIPAL('app1') OBJTYPE  (QUEUE)   AUTHADD(BROWSE,PUT,GET,INQ)
      example-tls.ini: |
        Service:
            Name=AuthorizationService
            EntryPoints=14
            SecurityPolicy=UserExternal
    ```
    The `MQSC` defines a channel called `MTLS.SVRCONN` and a queue called `EXAMPLE.QUEUE`. The channel is configured to allow access only to clients which present a certificate with a "common name" of `example-app1`. This is the common name used in one of the certificates created in [Creating a self-signed PKI using OpenSSL](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=manager-creating-self-signed-pki-using-openssl) ([Prerequisite](#prerequisites)). Connections on this channel with this common name are mapped to a user ID of `app1`, which is authorized to connect to the queue manager, and to access the example queue. The `INI` file enables a security policy which means that the `app1` user ID does not need to exist in an external user registry — it exists only as a name in this configuration.
  
2. Apply the `ConfigMap` `YAML` file, for example with:
   ```
   kubectl apply -f configmap.yaml
   ```

3. Deploy the queue manager.<br>
    Create a new queue manager using the following custom resource `YAML` in the same namespace as the previous step.<br>
    Create a file containing the following `YAML`, for example named `queuemanager.yaml`. If you accept the license agreement, change `accept: false` to `accept: true`. Please refer to [mq.ibm.com/v1beta1: Current license versions](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=reference-licensing-api-references-mq-operator#ctr_api_ref__v1beta1_license_current) for details on the license.
    ```
    apiVersion: mq.ibm.com/v1beta1
    kind: QueueManager
    metadata:
      name: exampleqm
    spec:
      license:
        accept: false
        license: L-NUUP-23NH8Y
        use: Production
      queueManager:
        name: EXAMPLEQM
        mqsc:
        - configMap:
            name: example-tls-configmap
            items:
            - example-tls.mqsc
        ini:
        - configMap:
            name: example-tls-configmap
            items:
            - example-tls.ini
        storage:
          queueManager:
            type: ephemeral
        route:
          enabled: false
        metrics:
          serviceMonitor:
            enabled: false
      version: 9.4.3.0-r1
      pki:
        keys:
          - name: default
            secret:
              secretName: example-qm-tls
              items:
                - tls.key
                - tls.crt
                - ca.crt
    ```
    - Note that the Secret `example-qm-tls` was created in [Creating a self-signed PKI using OpenSSL](https://www.ibm.com/docs/en/ibm-mq/9.4.x?topic=manager-creating-self-signed-pki-using-openssl) ([Prerequisite](#prerequisites)), and the `ConfigMap` `example-tls-configmap` was created in Step 1.
    - `spec.queueManager.route.enabled` and `spec.queueManager.metrics.serviceMonitor.enabled` are set to `false` as these are RedHat OpenShift specific features that are enabled by default. They must be disabled explicitly on AWS EKS.

4. Apply the queue manager `YAML` file, for example with:
    ```
    kubectl apply -f queuemanager.yaml
    ```

5. Confirm that the queue manager is running<br>
    The queue manager is now being deployed. Confirm it's `Phase` is `Running` before proceeding, for example by running:
    ```
    kubectl get qmgr exampleqm
    ```

6. Create a `LoadBalancer` `Service` to facilitate a TLS connection to a queue manager from outside of your cluster.<br>
    Create a new `LoadBalancer` using the following `YAML` in the same namespace as the previous steps. Create a file containing the following `YAML`, for example named `loadbalancer.yaml`, setting the value:
      - `LOAD_BALANCER_NAME` to a unique name for the `LoadBalancer`
    ```
    apiVersion: v1
    kind: Service
    metadata:
      name: LOAD_BALANCER_NAME
      annotations:
        service.beta.kubernetes.io/aws-load-balancer-type: external
        service.beta.kubernetes.io/aws-load-balancer-scheme: internet-facing
        service.beta.kubernetes.io/aws-load-balancer-nlb-target-type: instance
    spec:
      type: LoadBalancer
      ports:
        - port: 1414
          targetPort: 1414
          name: qmgr
      selector:
        app.kubernetes.io/name: ibm-mq
        app.kubernetes.io/instance: exampleqm
    ```
    The values within `spec.ports` identify the port information of your queue manager, such as port `1414` which is used for queue manager traffic. These values can be verified by checking the queue manager `Service` of your queue manager by running:
      ```
      kubectl get svc <QUEUE_MANAGER_SERVICE> -o jsonpath="{.spec.ports[]}{'\n'}"
      ```
      - Where `QUEUE_MANAGER_SERVICE` is the queue manager `Service` of your queue manager.<br>
         This will be in the form `<QUEUE_MANAGER_NAME>-ibm-mq` and can be found by running:
         ```
         kubectl get svc
         ```

    The values within `spec.selector` are used to identify your queue manager by matching against Kubernetes `Labels` on a `Service`. The values in the `LoadBalancer` should match those in the queue manager `Service` of your queue manager. These can be found by running:
      ```
      kubectl get svc <QUEUE_MANAGER_SERVICE> -o jsonpath="{.metadata.labels}{'\n'}"
      ```

    For more information about Load Balancers in AWS, please refer to [Getting started with Network Load Balancers](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/network-load-balancer-getting-started.html)

7. Apply the `LoadBalanceer` `YAML` file, for example with:
    ```
    kubectl apply -f loadbalancer.yaml
    ```

8. Verify the `LoadBalancer` has been created:
    ```
    kubectl get svc <LOAD_BALANCER_NAME>
    ```

9. The Amazon Load Balancer Controller will take several minutes to provision and register its targets. Once your `LoadBalancer` is ready, you will see the status reported as `active` when running:
    ```
    aws elbv2 describe-load-balancers --query 'LoadBalancers[*].[LoadBalancerName,State.Code]' --output text
    ```

10. Retrieve the `LoadBalancer` hostname:
    ```
    kubectl get svc <LOAD_BALANCER_NAME> -o jsonpath="{.status.loadBalancer.ingress[*].hostname}{'\n'}"
    ```

11. Create a IBM MQ Client Channel Definition Table (CCDT)<br>
    Create a file called `ccdt.json` in the current directory with the following contents, setting the value of the `host` in your CCDT as the `hostname` from the previous step:
    ```
    {
        "channel":
        [
            {
                "name": "MTLS.SVRCONN",
                "clientConnection":
                {
                    "connection":
                    [
                        {
                            "host": "HOSTNAME FROM PREVIOUS STEP",
                            "port": 1414
                        }
                    ],
                    "queueManager": "EXAMPLEQM"
                },
                "transmissionSecurity":
                {
                  "cipherSpecification": "ANY_TLS13",
                  "certificateLabel": "example-app1"
                },
                "type": "clientConnection"
            }
       ]
    }
    ```
    
    The `LoadBalancer` `Service` is exposing the queue manager on port 1414.

    If you have used a different channel name, then you will also need to adjust that. The mutual TLS example on this page uses a channel named `MTLS.SVRCONN` that was created in the MQSC in the configmap created earlier.

    For more details, please refer to [Configuring a JSON format CCDT](https://www.ibm.com/docs/en/SSFKSJ_9.4.0/configure/q132890_.html)


12. Create an client `INI` file to configure the connection details<br>
    Create a file called `mqclient.ini` in the current directory. This file will be read by **`amqsputc`** and **`amqsgetc`**. Set the value of `SSLKeyRepositoryPassword` to the password you chose when creating the `PKCS#12` file.
    ```
    Channels:
      ChannelDefinitionDirectory=.
      ChannelDefinitionFile=ccdt.json
    SSL:
      OutboundSNI=HOSTNAME
      SSLKeyRepository=example-app1.p12
      SSLKeyRepositoryPassword=PASSWORD USED WHEN CREATING THE p12 FILE
    ```
    There are other ways to set the key store password, including using an encrypted password. For more information please refer to [Supplying the key repository password for an IBM MQ MQI client on AIX®, Linux, and Windows](https://www.ibm.com/docs/en/SSFKSJ_9.4.0/secure/supkeypaswrdclialw.html)

13. If you are using an `arm64` Apple Mac, then you need to configure an additional environment variable:
    ```
    export MQSSLTRUSTSTORE=example-app1-chain.crt
    ```
    This file contains the full certificate chain, including the application and CA certificates.

14. Put messages to the queue<br>
    Run the command:
    ```
    /opt/mqm/samp/bin/amqsputc EXAMPLE.QUEUE EXAMPLEQM
    ```
    If connection to the queue manager is successful, the following response is output:
    ```
    target queue is EXAMPLE.QUEUE
    ```
    Put several messages to the queue, by entering some text then pressing Enter each time.<br><br>
    To finish, press Enter twice.

15. Retrieve the messages from the queue<br>
    Run the command:
    ```
    /opt/mqm/samp/bin/amqsgetc EXAMPLE.QUEUE EXAMPLEQM
    ```
    The messages you added in the previous step have been consumed, and are output. After a few seconds, the command exits.

## Results
Congratulations, you have successfully tested the connection to a queue manager with TLS enabled, and shown that you can securely put and get messages to the queue manager from a client whilst passing the traffic through the `LoadBalancer` Service.