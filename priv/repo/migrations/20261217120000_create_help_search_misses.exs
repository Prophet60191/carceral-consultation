defmodule Claper.Repo.Migrations.CreateHelpSearchMisses do
  use Ecto.Migration

  def change do
    create table(:help_search_misses) do
      add :query, :string, size: 160, null: false
      add :area, :string, size: 64
      add :count, :integer, default: 1, null: false
      add :first_seen_at, :utc_datetime, null: false
      add :last_seen_at, :utc_datetime, null: false
      add :dismissed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:help_search_misses, [:query])
    create index(:help_search_misses, [:dismissed_at, :count, :last_seen_at])
  end
end
