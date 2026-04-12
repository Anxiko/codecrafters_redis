defmodule Server.Command.Echo do
  use Server.Command.Base, commands: "echo"

  @impl true
  def execute(client, command, [word]) when command in @commands do
    Server.Command.respond(client, word)
  end
end
