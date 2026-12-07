# OCL Helm Chart

Helm chart for deploying [OCL (Open Concept Lab)](https://openconceptlab.org), a terminology server,
on Kubernetes: the [oclapi2](https://github.com/OpenConceptLab/oclapi2) API with its Celery workers,
the [oclweb2](https://github.com/OpenConceptLab/oclweb2) UI, Redis and Elasticsearch. PostgreSQL is
external.

## Installation

Create the database and the two Secrets described in the chart's
[prerequisites](charts/ocl/README.md#prerequisites), then:

```bash
helm repo add ocl https://promptlylabs.github.io/ocl-helm-chart
helm repo update
helm install ocl ocl/ocl --values my-values.yaml
```

See [charts/ocl/README.md](charts/ocl/README.md) for full configuration documentation.

## Contributing

Contributions are welcome! Please open an issue or submit a pull request.

## License

[Apache License 2.0](LICENSE)
