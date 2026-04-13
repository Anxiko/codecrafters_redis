defmodule Server.Command.Pop do
  use Server.Command.Base, commands: "lpop"

  alias Redis.Types.Implementations.Array
  alias Redis.Types.Implementations.SimpleError

  @impl true
  def execute(client, command, [key | opts]) when command in @commands do
    with {:ok, count} <- parse_opts(opts),
         {:ok, elements_or_elements} <- Server.Memory.pop(key, count) do
      case elements_or_elements do
        elements when is_list(elements) ->
          Array.new(elements)

        element ->
          element
      end
    else
      {:error, error} ->
        error
        |> inspect()
        |> SimpleError.new()
    end
    |> then(&Server.Command.respond(client, &1))
  end

  defp parse_opts([]), do: {:ok, nil}

  defp parse_opts([count]) do
    count
    |> Redis.Types.to_term()
    |> Integer.parse()
    |> case do
      {count, ""} when count >= 0 -> {:ok, count}
      _ -> {:error, :invalid_argument}
    end
  end

  defp parse_opts(opts) when is_list(opts) do
    {:error, :invalid_arguments}
  end
end
