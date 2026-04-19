defmodule Server.Command.BlockingPop do
  use Server.Command.Base, commands: "blpop"

  alias Redis.Types.Implementations.Array
  alias Redis.Types.Implementations.SimpleError

  def execute(client, command, [key, timeout]) when command in @commands do
    with {_, {timeout, ""}} when timeout >= 0 <- {:timeout, Integer.parse(timeout)} do
      case Server.Memory.blocking_pop(key, timeout) do
        {:ok, result} ->
          {:ok, result}

        :blocked ->
          receive do
            {:pop, value} ->
              {:ok, value}

            :timeout ->
              {:ok, Array.new(nil)}
          end
      end
    else
      {:timeout, _} -> {:error, :invalid_timeout}
    end
    |> case do
      {:ok, result} ->
        result

      {:error, error} ->
        error
        |> inspect()
        |> SimpleError.new()
    end
    |> then(&Server.Command.respond(client, &1))
  end
end
