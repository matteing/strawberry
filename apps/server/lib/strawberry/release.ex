defmodule Strawberry.Release do
  @moduledoc "Database and account setup for a Strawberry release."

  alias Strawberry.{Accounts, Repo}

  def migrate do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(Repo, &Ecto.Migrator.run(&1, :up, all: true))
    :ok
  end

  def bootstrap do
    load_app()
    {:ok, _} = Application.ensure_all_started(:bcrypt_elixir)

    accounts = [
      {:superuser, System.fetch_env!("STRAWBERRY_ADMIN_USERNAME"),
       System.fetch_env!("STRAWBERRY_ADMIN_PASSWORD")},
      {:regular, System.fetch_env!("STRAWBERRY_USER_USERNAME"),
       System.fetch_env!("STRAWBERRY_USER_PASSWORD")}
    ]

    {:ok, result, _} =
      Ecto.Migrator.with_repo(Repo, fn _repo ->
        Repo.transact(fn ->
          Enum.reduce_while(accounts, {:ok, :created}, fn {role, username, password}, result ->
            case Accounts.bootstrap_user(role, username, password) do
              {:ok, _user} -> {:cont, result}
              {:error, _changeset} -> {:halt, {:error, role}}
            end
          end)
        end)
      end)

    case result do
      {:ok, :created} ->
        IO.puts("Created both Strawberry accounts.")

      {:error, role} ->
        raise "Could not create the #{role} account. Check the username and password and whether the account already exists."
    end
  end

  defp load_app do
    case Application.load(:strawberry) do
      :ok -> :ok
      {:error, {:already_loaded, :strawberry}} -> :ok
    end
  end
end
