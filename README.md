# Procurement Azure Project

<p align="center">
  <img src="architecture-overview.png" alt="Architecture Overview" width="100%">
</p>

Data flows from the source systems on the left through ingestion, transformation, and out to consumption, with orchestration, governance, and CI/CD wrapped around the pipeline rather than sitting in a separate afterthought.

- **Ingestion** — Azure Data Factory, driven by metadata rather than one pipeline per table.
- **Transformation** — Databricks (PySpark, Delta Lake), through Bronze, Silver, and Gold layers.
- **Orchestration** — Azure Data Factory pipelines plus a SQL database holding the control/metadata and audit tables.
- **Governance & Security** — Unity Catalog, Azure Key Vault, and Azure Logic Apps for automated email notifications.
- **CI/CD** — GitHub, for both the Azure Data Factory and Databricks repos.
- **Consumption** — Databricks AI/BI Dashboards, Genie Agents, and Genie ONE.

## Key Features

- **Metadata-driven ingestion** — a single Azure Data Factory pipeline ingests every source, relational or file-based, based on rows in a SQL control table. Onboarding a new source means adding a row, not building a pipeline.
- **Full and incremental loads** — full-reload, append, and watermark-based merge load strategies, all handled by the same generic notebooks.
- **Bronze–Silver–Gold medallion architecture** — raw, standardized, and curated reporting layers on Delta Lake, with a supporting calendar dimension table.
- **Automated auditing & alerting** — every stage of every run is logged, and a status email (with a dynamic subject and an HTML results table) goes out automatically via Azure Logic Apps, whether the pipeline succeeds or fails.
- **Governed, credential-less storage access** — Unity Catalog storage credentials and managed identities throughout; no account keys or passwords in any pipeline definition.
- **CI/CD for both platforms** — feature-branch and pull-request workflows for Azure Data Factory and Databricks Repos alike.
- **Multiple consumption surfaces** — a multi-page Databricks dashboard, a scoped Genie Agent, and a workspace-wide Genie ONE natural-language interface, all built on the same gold tables.

## Repository Structure

| Folder | Purpose |
|:--|:--|
| [`ADF/`](ADF/) | Azure Data Factory pipelines, datasets, linked services, and related orchestration assets. |
| [`Databricks/`](Databricks/) | Databricks notebooks and code for ingestion, transformation, and consumption. |
| [`Gold_STTM/`](Gold_STTM/) | Gold-layer source-to-target mapping specifications. |
| [`Metadata Table Queries/`](Metadata%20Table%20Queries/) | SQL queries for creating and maintaining metadata and control tables. |
| [`README.md`](README.md) | Project overview and architecture documentation. |
