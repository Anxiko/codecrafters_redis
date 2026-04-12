defmodule Server.Command.Set do
  use Server.Command.Base, commands: "set"

  @impl true
  def execute(client, command, [key, value | arguments]) when command in @commands do
    parsed_opts = parse_set_opts(arguments)

    Server.Memory.set(key, value, parsed_opts)

    "OK"
    |> Redis.Types.Implementations.SimpleString.new()
    |> Redis.Types.to_string()
    |> then(&:gen_tcp.send(client, &1))
  end

  defp parse_set_opts(opts) do
    opts
    |> Enum.map(&Redis.Types.to_term/1)
    |> parse_set_opts(Keyword.new())
  end

  defp parse_set_opts(["PX", ms | opts], acc) do
    acc = Keyword.put(acc, :expiration, {:millisecond, String.to_integer(ms)})

    parse_set_opts(opts, acc)
  end

  defp parse_set_opts([], acc), do: acc
end
