defmodule Server.Command.Pop do
  use Server.Command.Base, commands: "lpop"

  alias Redis.Types.Implementations.SimpleError

  @impl true
  def execute(client, command, [key]) when command in @commands do
    key
    |> Server.Memory.pop()
    |> case do
      {:ok, element} ->
        element

      {:error, error} ->
        error
        |> inspect()
        |> SimpleError.new()
    end
    |> then(&Server.Command.respond(client, &1))
  end
end
