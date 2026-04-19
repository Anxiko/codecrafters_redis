defmodule Server.Command.ListLength do
  alias Redis.Types.Implementations.Integer
  alias Redis.Types.Implementations.SimpleError

  @behaviour Server.Command

  @command "llen"

  @impl true
  def commands, do: [@command]

  @impl true
  @spec execute(any(), any(), any()) ::
          :ok
          | {:error,
             atom()
             | {:invalid_arguments, any()}
             | {:invalid_command, any()}
             | {:timeout, binary() | list()}}
  def execute(client, @command, [key]) do
    key
    |> Server.Memory.l_len()
    |> case do
      {:ok, count} ->
        Integer.new(count)

      {:error, error} ->
        error
        |> inspect()
        |> SimpleError.new()
    end
    |> then(&Server.Command.respond(client, &1))
  end

  def execute(_client, @command, arguments) do
    {:error, {:invalid_arguments, arguments}}
  end

  def execute(_client, command, _arguments) do
    {:error, {:invalid_command, command}}
  end
end
