# Architecture-Decision Report — <Your Name>

**Capstone dataset:** <what it is, source, and why it fits>
**One-line pipeline summary:** <e.g., "Batch + streaming trip data → S3 lakehouse → Glue/Athena star schema → RAG-searchable serving layer, orchestrated by Step Functions.">

## 1. Architecture diagram

Insert one diagram (draw.io) showing the flow: sources → ingestion → storage zones → transform → catalog/model → serve → (AI) → with security/monitoring as cross-cutting. Label each box with the AWS service used.

## 2. Decision log

For each **major** choice, one row. Justify with a trade-off, not just a name.

| Decision | Chosen | Alternatives considered | Why (cost / performance / scale / reliability / constraint) |
|---|---|---|---|
| Ingestion (batch) | | | |
| Ingestion (streaming) | | | |
| Storage / file format | | | |
| Transformation engine | | | |
| Orchestration | | | |
| Data model | | | |
| Serving layer | | | |
| AI / vector approach | | | |
| Security (encryption/secrets) | | | |

## 3. Well-Architected reflection

Two–three sentences each, referencing the **Analytics Lens**:
- **Cost optimization:** <how the design controls spend>
- **Performance efficiency:** <what makes it fast enough>
- **Reliability:** <what happens when a step fails>
- **Security:** <how data is protected end to end>

## 4. Environment constraints & substitutions

Which managed services you would use in production but could not exercise locally
(Redshift, QuickSight, Lake Formation, DataBrew, managed Kafka), what you used
instead, and what you would change on real AWS. Be specific about what the
substitution costs you.

Which blocked services did you route around, and how? (e.g., Redshift → Athena modeling; Bedrock → BYO-key RAG; QuickSight → Athena/notebook.) Note what would change in a full AWS account.

## 5. What you'd do next
Two–three concrete improvements if you had another two weeks.
