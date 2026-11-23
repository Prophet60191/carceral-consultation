defmodule Claper.Repo.Migrations.CreateEventBlocks do
  use Ecto.Migration

  # Blocks get their own table (docs/BLOCKING.md, 2026-11-22), so a block can
  # be undone: each one keeps the name the person used, who blocked them and
  # when, for the event's Blocked list. Until now a block was only an id in
  # presentation_states.banned. Those are copied here (without a name: their
  # messages, the only place a name was kept, were deleted with the block),
  # then the old column goes.
  def up do
    create table(:event_blocks) do
      add :event_id, references(:events, on_delete: :delete_all), null: false
      # The attendee's browser code, or a signed-in person's user id as text
      # (the same values the room has always compared)
      add :identifier, :string, null: false
      add :name, :string
      add :blocked_by_id, references(:users, on_delete: :nilify_all)

      timestamps()
    end

    create unique_index(:event_blocks, [:event_id, :identifier])

    execute("""
    INSERT INTO event_blocks (event_id, identifier, inserted_at, updated_at)
    SELECT DISTINCT pf.event_id, b.identifier, ps.updated_at, ps.updated_at
    FROM presentation_states ps
    JOIN presentation_files pf ON pf.id = ps.presentation_file_id
    CROSS JOIN LATERAL unnest(ps.banned) AS b(identifier)
    WHERE pf.event_id IS NOT NULL AND b.identifier IS NOT NULL
    ON CONFLICT DO NOTHING
    """)

    alter table(:presentation_states) do
      remove :banned
    end
  end

  def down do
    alter table(:presentation_states) do
      add :banned, {:array, :string}, default: []
    end

    flush()

    execute("""
    UPDATE presentation_states ps
    SET banned = blocks.ids
    FROM (
      SELECT pf.id AS presentation_file_id, array_agg(eb.identifier) AS ids
      FROM event_blocks eb
      JOIN presentation_files pf ON pf.event_id = eb.event_id
      GROUP BY pf.id
    ) blocks
    WHERE ps.presentation_file_id = blocks.presentation_file_id
    """)

    drop table(:event_blocks)
  end
end
