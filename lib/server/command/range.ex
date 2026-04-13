defmodule Server.Command.Range do
  use Server.Command.Base, commands: "lrange"

  alias Redis.Types.Implementations.Array
  alias Redis.Types.Implementations.SimpleError

  @impl true
  def execute(client, command, [key, start, stop]) when command in @commands do
    with {:ok, start, stop} <- parse_options(start, stop),
         {:ok, elements} <- Server.Memory.l_range(key, start, stop) do
      Array.new(elements)
    else
      {:error, error} ->
        error
        |> inspect()
        |> SimpleError.new()
    end
    |> then(&Server.Command.respond(client, &1))
  end

  defp parse_index(index) do
    index
    |> Redis.Types.to_term()
    |> Integer.parse()
    |> case do
      {index, ""} ->
        {:ok, index}

      _ ->
        {:error, {:invalid_index, index}}
    end
  end

  defp parse_options(start, stop) do
    with {:ok, start} <- parse_index(start),
         {:ok, stop} <- parse_index(stop) do
      {:ok, start, stop}
    end
  end
end
