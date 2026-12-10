# Modelo de Dados — SignalX

Este documento descreve o esquema relacional do PostgreSQL utilizado no MVP do SignalX, definido na migration `backend/src/main/resources/db/migration/V2__create_incident_tables.sql`.

> **Observação:** Os dados de clientes e topologia são 100% sintéticos e reconstruídos a partir da semente fixa do simulador. Alterações futuras de esquema devem ser criadas em uma nova migration (`V3__descricao.sql`), sem editar a `V2`.

---

## Diagrama Entidade-Relacionamento (ER)

```mermaid
erDiagram
    incidents {
        uuid id PK
        varchar code UK
        varchar status
        varchar probable_cause
        varchar root_node_id
        varchar root_node_type
        varchar root_node_name
        varchar area_names
        int affected_count
        timestamptz first_event_at
        timestamptz opened_at
        timestamptz resolved_at
        uuid merged_into FK
    }
    incident_customers {
        uuid incident_id PK,FK
        varchar customer_id PK
        varchar down_reason
        timestamptz linked_at
        timestamptz notified_at
        timestamptz restored_at
    }
    incident_timeline {
        bigserial id PK
        uuid incident_id FK
        timestamptz at
        varchar type
        varchar message
    }
    customer_notifications {
        bigserial id PK
        uuid incident_id FK
        varchar customer_id
        varchar kind
        varchar channel
        varchar message
        timestamptz sent_at
    }
    customer_contacts {
        varchar event_id PK
        varchar customer_id
        timestamptz occurred_at
        timestamptz received_at
        uuid incident_id FK
        varchar outcome
    }
    scenario_faults {
        varchar fault_id PK
        varchar cause
        varchar node_id
        varchar origin
        timestamptz started_at
        timestamptz ended_at
        int affected_customers
    }

    incidents ||--o{ incident_customers : afeta
    incidents ||--o{ incident_timeline : registra
    incidents ||--o{ customer_notifications : avisa
    incidents ||--o{ customer_contacts : recebe
```

---

## Resumo das tabelas

| Tabela | Papel no sistema |
| :--- | :--- |
| `incidents` | Armazena cada falha massiva detectada (status, causa provável, nó raiz, áreas afetadas, contagem de clientes e timestamps de detecção/encerramento). Usa a sequence `incident_code_seq` para códigos sequenciais e `merged_into` para consolidar incidentes mesclados. |
| `incident_customers` | Vincula cada cliente afetado a um incidente, registrando motivo da queda (`down_reason`) e horários de vínculo, notificação e normalização. |
| `incident_timeline` | Linha do tempo cronológica de eventos relevantes de cada incidente (abertura, atualizações, avisos e encerramento). |
| `customer_notifications` | Registro dos avisos simulados enviados aos clientes no início (`START`) e na normalização (`RESOLVED`) da falha (sem envio real de SMS/WhatsApp). |
| `customer_contacts` | Contatos simulados de clientes com o atendimento, indicando se chegaram vinculados a um incidente e o resultado (`outcome`). |
| `scenario_faults` | Gabarito (*ground truth*) publicado pelo simulador com as falhas reais injetadas; usado exclusivamente para calcular métricas de acurácia no Demo Day. |

---

## Regras de integridade e garantias no banco

1. **Um único incidente ativo por local de falha (`incidents_one_active_per_node`)**
   * **Implementação:** índice único parcial `CREATE UNIQUE INDEX incidents_one_active_per_node ON incidents (root_node_id) WHERE status = 'ACTIVE';`.
   * **Efeito:** impede que a mesma falha na infraestrutura abra incidentes duplicados simultaneamente para o mesmo `root_node_id`. Como o filtro aplica-se apenas a `status = 'ACTIVE'`, o mesmo equipamento pode ter múltiplos registros históricos já encerrados (`RESOLVED`) ou consolidados (`MERGED`).

2. **Cliente vinculado no máximo uma vez por incidente (`PK (incident_id, customer_id)`)**
   * **Implementação:** chave primária composta `PRIMARY KEY (incident_id, customer_id)` na tabela `incident_customers`.
   * **Efeito:** garante que novos eventos de queda ou agregação progressiva nunca dupliquem o vínculo nem inflem a contagem de clientes impactados dentro de um mesmo incidente.

3. **Consumo idempotente de contatos de suporte (`PK event_id`)**
   * **Implementação:** chave primária `event_id VARCHAR(40) PRIMARY KEY` na tabela `customer_contacts`.
   * **Efeito:** cada evento de contato possui um identificador único; caso a fila reentregue a mesma mensagem, o banco evita gravações duplicadas e preserva a precisão das métricas de atendimento.

4. **Validação de domínio e índices de consulta**
   * Restrições `CHECK` limitam `incidents.status` a `('ACTIVE', 'RESOLVED', 'MERGED')` e `customer_notifications.kind` a `('START', 'RESOLVED')`.
   * Índices dedicados (`incidents_status_opened`, `incident_customers_customer`, `incident_timeline_incident`, `customer_notifications_customer`, `customer_notifications_incident` e `customer_contacts_customer`) aceleram o painel de operação e a consulta de atendimento por cliente.

---

## Consultas SQL para o pitch e validação da banca

Com o ambiente rodando via Docker Compose, abra o terminal do PostgreSQL:

```bash
docker compose exec db psql -U postgres -d hackathon
```

### 1. Incidentes por causa provável e tempo médio de detecção (segundos)

Mede o volume de falhas detectadas por causa e o tempo médio entre o primeiro evento de queda (`first_event_at`) e a abertura do incidente (`opened_at`):

```sql
SELECT probable_cause,
       count(*),
       round(avg(extract(epoch FROM opened_at - first_event_at))) AS seg
FROM incidents
GROUP BY 1;
```

### 2. Contatos de clientes agrupados por resultado (`outcome`)

Mostra quantos contatos simulados com o atendimento foram evitados/interceptados após o aviso ou atendidos sob incidente ativo:

```sql
SELECT outcome, count(*)
FROM customer_contacts
GROUP BY 1;
```