defmodule Server do
  @moduledoc """
  Your implementation of a Redis server
  """

  use Application

  def start(_type, _args) do
    children = [
      {Server.Memory, %{}},
      {Task, fn -> Server.listen() end}
    ]

    Supervisor.start_link(children, strategy: :one_for_one)
  end

  @doc """
  Listen for incoming connections
  """
  def listen() do
    # You can use print statements as follows for debugging, they'll be visible when running tests.
    IO.puts("Logs from your program will appear here!")

    # Uncomment the code below to pass the first stage
    #
    # # Since the tester restarts your program quite often, setting SO_REUSEADDR
    # # ensures that we don't run into 'Address already in use' errors
    {:ok, socket} = :gen_tcp.listen(6379, [:binary, active: false, reuseaddr: true])
    server_loop(socket)
  end

  defp server_loop(socket) do
    {:ok, client} = :gen_tcp.accept(socket)

    Task.start(fn ->
      handle_client(client)
    end)

    server_loop(socket)
  end

  defp handle_client(client) do
    case :gen_tcp.recv(client, 0) do
      {:ok, command} ->
        run_command(client, command)
        handle_client(client)

      {:error, :closed} ->
        nil
    end
  end

  defp run_command(client, command) do
    {:ok, command} =
      Redis.Types.parse_value(command)

    [command | args] = Redis.Types.to_term(command)

    case {String.downcase(command), args} do
      {"echo", [word]} ->
        word
        |> Redis.Types.Implementations.BulkString.new()
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"ping", []} ->
        "PONG"
        |> Redis.Types.Implementations.SimpleString.new()
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"set", [key, value]} ->
        Server.Memory.set(key, value)

        "OK"
        |> Redis.Types.Implementations.SimpleString.new()
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"get", [key]} ->
        key
        |> Server.Memory.get()
        |> case do
          {:ok, value} ->
            Redis.Types.Implementations.BulkString.new(value)

          :error ->
            Redis.Types.Implementations.BulkString.new(nil)
        end
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))
    end
  end
end

defmodule CLI do
  def main(_args) do
    # Start the Server application
    {:ok, _pid} = Application.ensure_all_started(:codecrafters_redis)

    # Run forever
    Process.sleep(:infinity)
  end
end
