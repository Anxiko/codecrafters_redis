defmodule Server.Command do
  @type t() :: module()
  @type client() :: :gen_tcp.socket()

  @commands_mapping [
                      Server.Command.Ping,
                      Server.Command.ListLength,
                      Server.Command.Echo,
                      Server.Command.Set,
                      Server.Command.Get,
                      Server.Command.Push,
                      Server.Command.Range,
                      Server.Command.Pop,
                      Server.Command.BlockingPop
                    ]
                    |> Enum.flat_map(fn command_module ->
                      command_module.commands()
                      |> List.wrap()
                      |> Enum.map(fn command -> {command, command_module} end)
                    end)
                    |> Map.new()

  @callback execute(client :: client(), command :: String.t(), arguments :: list(Redis.Types.t())) ::
              :ok | {:error, any()}

  @callback commands() :: list(String.t())

  @spec respond(client :: client(), value :: Redis.Types.t()) :: :ok | {:error, any()}
  def respond(client, value) do
    value
    |> Redis.Types.to_string()
    |> then(&:gen_tcp.send(client, &1))
  end

  @spec dispatch(client :: client(), command :: String.t(), arguments :: list(Redis.Types.t())) ::
          :ok | {:error, any()}
  def dispatch(client, command, arguments) do
    case Map.fetch(@commands_mapping, command) do
      {:ok, command_module} ->
        command_module.execute(client, command, arguments)

      :error ->
        {:error, :invalid_command}
    end
  end
end
