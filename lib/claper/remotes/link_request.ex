defmodule Claper.Remotes.LinkRequest do
  @moduledoc "A remote waiting to be linked to an account (`Claper.Remotes`)."
  use Ecto.Schema
  import Ecto.Changeset

  schema "remote_link_requests" do
    field :device_code_hash, :binary
    field :key_hash, :binary
    field :user_code, :string
    field :name, :string
    field :expires_at, :utc_datetime
    belongs_to :user, Claper.Accounts.User

    timestamps()
  end

  def changeset(request, attrs) do
    request
    |> cast(attrs, [:device_code_hash, :key_hash, :user_code, :name, :expires_at])
    |> validate_required([:device_code_hash, :key_hash, :user_code, :name, :expires_at])
    |> unique_constraint(:user_code)
    |> unique_constraint(:device_code_hash)
  end
end
