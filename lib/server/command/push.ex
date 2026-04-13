defmodule Server.Command.Push do
  use Server.Command.Base, commands: ["lpush", "rpush"]

  alias Redis.Types.Implementations.Integer, as: SimpleInteger
  alias Redis.Types.Implementations.SimpleError

  @impl true
  def execute(client, command, [key | elements]) when command in @commands do
    case command do
      "lpush" -> :left
      "rpush" -> :right
    end
    |> then(&Server.Memory.push(key, elements, &1))
    |> case do
      {:ok, count} ->
        SimpleInteger.new(count)

      {:error, error} ->
        error
        |> inspect()
        |> SimpleError.new()
    end
    |> then(&Server.Command.respond(client, &1))
  end
end
