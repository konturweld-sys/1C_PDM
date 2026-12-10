# PDM EOR confirmation consumer — contract v1

## Purpose

This package receives the EOR confirmation for a PDM nomenclature object after EOR has registered the corporate entity. It stores the corporate `EntityId` against the existing PDM `Справочник.Номенклатура` reference.

This is the receiving half of the flow only. It does not implement the PDM → EOR Outbox publisher.

## Route and event

- Direction: EOR → PDM.
- Queue: `eor_to_pdm_events`.
- Event type: `EntityRegistrationConfirmed`.
- Schema version: `1.0`.
- Entity type: `Nomenclature`.

The consumer accepts only confirmations whose envelope `SourceSystemInstance` matches the configured EOR instance. The payload must contain the original PDM `SourceSystemInstance`, `SourceObjectId`, `EntityType`, and `RequestMessageId`. The payload source object ID and entity type must match the envelope.

## Persistence and idempotency

Two non-periodic managed-lock information registers were added:

- `ПДМ_СвязиEOR`: composite key `ОбъектPDM + EntityId`; stores the PDM instance, original request MessageId and registration timestamp.
- `ПДМ_ВходящиеСобытияEOR`: key `EORSystemInstance + MessageId`; stores the original envelope JSON, IDs, processing status and timestamp.

The original envelope JSON is retained, not reserialized. A repeated MessageId with byte-for-byte identical JSON is treated as an idempotent duplicate. Reuse of a MessageId with different JSON is rejected. Existing PDM-object or EntityId mappings are never overwritten: a conflicting pair is rejected.

The mapping and Inbox row are written in one database transaction. Broker ACK is sent only after that transaction commits.

## Runtime settings

The transport reads the protected file:

`C:\\1C\\PDM\\RabbitMQ.json`

Required JSON properties:

- `Server`
- `Port`
- `Username`
- `Password`
- `VirtualHost`
- `SourceSystemInstance` — configured PDM instance identifier
- `EORSystemInstance` — configured EOR instance identifier

The PinkRabbitMQ component is loaded from:

`C:\\1C\\ExternalComponents\\PinkRabbitMQ\\PinkRabbitMQ64.dll`

Credentials are not stored in the repository. The adapter uses manual acknowledgement and does not declare, delete, or modify exchanges, queues, or bindings.

## Execution and safety

- No scheduled job was added.
- No automatic consumer startup was added.
- The entry point is `ПДМ_RabbitMQConsumer.ОбработатьПакетEORИзФайла(Лимит)`.
- Do not invoke it until the DLL, protected settings, queue policy and DLX/TTL retry behavior have been verified on the test environment.
- Processing errors are left unacknowledged; connection release is expected to cause broker redelivery. The final retry/dead-letter behavior depends on the broker policy and is not configured by this package.

## Verification status

Repository-level static checks cover metadata registration, queue name, event handler, persistence-before-ACK ordering and absence of an automatic job. XML well-formedness was checked after generation.

Not yet verified:
- compilation/import in the PDM 8.3.12 configuration;
- PinkRabbitMQ loading and runtime API compatibility on the PDM host;
- live RabbitMQ delivery, ACK loss, redelivery and DLX/TTL behavior;
- end-to-end registration from PDM Outbox through EOR and back.

This package must not be described as compiled or live-tested until those checks are completed.
