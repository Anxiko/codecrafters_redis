defmodule Server do
  @moduledoc """
  Your implementation of a Redis server
  """

  use Application

  def start(_type, _args) do
    Supervisor.start_link([{Task, fn -> Server.listen() end}], strategy: :one_for_one)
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
    data = recv_all(client)
    IO.inspect(data, label: "Data from #{inspect(client)}")
    :gen_tcp.send(client, "+PONG\r\n")
    handle_client(client)
  end

  defp recv_all(client, payload \\ []) do
    case :gen_tcp.recv(client, 0) do
      {:ok, packet} ->
        [packet | payload]

      {:error, :closed} ->
        payload
        |> Enum.reverse()
        |> Enum.join()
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
