defmodule Claper.Repo.Migrations.AddIsDemoToEvents do
  use Ecto.Migration

  def change do
    alter table(:events) do
      add :is_demo, :boolean, default: false, null: false
    end

    create index(:events, [:is_demo], where: "is_demo = true")
  end
end
