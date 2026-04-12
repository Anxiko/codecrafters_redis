defmodule Server.Command.Ping do
  use Server.Command.Base, commands: "ping"

  alias Redis.Types.Implementations.SimpleString

  @impl true
  def execute(client, command, []) when command in @commands do
    "PONG"
    |> SimpleString.new()
    |> then(&Server.Command.respond(client, &1))
  end
end
