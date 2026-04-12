defmodule Server.Command.Get do
  use Server.Command.Base, commands: "get"

  def execute(client, command, [key]) when command in @commands do
    key
    |> Server.Memory.get(current_datetime: DateTime.utc_now())
    |> case do
      nil ->
        Redis.Types.Implementations.BulkString.new(nil)

      value ->
        value
    end
    |> Redis.Types.to_string()
    |> then(&:gen_tcp.send(client, &1))
  end
end
