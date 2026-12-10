# PDM RabbitMQ Outbox / Dispatcher — foundation v1

## Status

The repository contains Outbox persistence and a manually invoked Dispatcher. It is not yet wired to the PDM nomenclature write lifecycle and is not enabled as a scheduled job.

## Guarantees

- Outbox insertion requires an active caller transaction.
- A MessageId reused with different JSON or a different destination is rejected.
- Only `pdm_to_eor_events` and `pdm_to_erp_events` are accepted.
- The Dispatcher publishes outside the database transaction.
- Publication uses default exchange, queue name as routing key, persistent delivery, mandatory routing and Publisher Confirms.
- The record becomes Sent only after a certain confirmed and routed result.
- Retries preserve the original MessageId and JSON.
- A lease owner and fencing check prevent a stale worker from finalizing another worker's lease.

## Execution boundary

Entry point: `ПДМ_RabbitMQOutbox.ОпубликоватьПакетИзФайла(Лимит)`.

The entry point is manual. Do not add a scheduled job or run against production until the source-field/lifecycle mapping, business event producer, installed DLL and test queue policies have been verified and the PDM → EOR → PDM flow has passed.

The source-side event producer must supply the complete Envelope, including MessageId, SourceSystemInstance, SourceObjectId, EntityType, EventType, SchemaVersion, EntityVersion, CorrelationId, CausationId, PayloadHash and Payload. The agreed full snapshot event name is `NomenclatureSnapshotPublished`.
