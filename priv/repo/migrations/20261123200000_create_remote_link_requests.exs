defmodule Claper.Repo.Migrations.CreateRemoteLinkRequests do
  use Ecto.Migration

  # Linking a remote control (the puck) to an account (docs/INTRO.md, "How the
  # puck follows the open event"). The remote asks for a link and shows the
  # short code; the person types the code under My account › Sessions and
  # activity, which links it at once; the remote then collects its key. A
  # request lives 10 minutes. The key itself is an ordinary account token
  # (users_tokens, context "remote"), so it ends with the account's other
  # tokens. The key is derived from the device code, so it is never stored.
  def change do
    create table(:remote_link_requests) do
      # sha256 of the secret only the remote holds
      add :device_code_hash, :binary, null: false
      # sha256 of the key the device code leads to (the users_tokens value)
      add :key_hash, :binary, null: false
      # What the person types, stored without the dash ("BCDFGHJK")
      add :user_code, :string, null: false
      # The remote's own name ("Puck"), shown under My account
      add :name, :string, null: false
      # Set when the person types the code
      add :user_id, references(:users, on_delete: :delete_all)
      add :expires_at, :utc_datetime, null: false

      timestamps()
    end

    create unique_index(:remote_link_requests, [:device_code_hash])
    create unique_index(:remote_link_requests, [:user_code])
  end
end
