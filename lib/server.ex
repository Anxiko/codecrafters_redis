defmodule Server do
  @moduledoc """
  Your implementation of a Redis server
  """

  use Application

  alias Redis.Types.Implementations.Array
  alias Redis.Types.Implementations.Integer, as: SimpleInteger
  alias Redis.Types.Implementations.SimpleError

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
    {:ok, %Array{value: [command | args]}} =
      Redis.Types.parse_value(command)

    IO.inspect(client, label: "Client")

    command
    |> Redis.Types.to_term()
    |> String.downcase()
    |> then(&{&1, args})
    |> case do
      {"echo", [word]} ->
        word
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"ping", []} ->
        "PONG"
        |> Redis.Types.Implementations.SimpleString.new()
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"set", [key, value | opts]} ->
        parsed_opts = parse_set_opts(opts)

        Server.Memory.set(key, value, parsed_opts)

        "OK"
        |> Redis.Types.Implementations.SimpleString.new()
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"get", [key]} ->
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

      {<<left_or_right::binary-size(1), "push">>, [key | elements]}
      when left_or_right in ["l", "r"] ->
        left_or_right
        |> case do
          "l" -> :left
          "r" -> :right
        end
        |> then(&Server.Memory.push(key, elements, &1))
        |> case do
          {:ok, count} ->
            SimpleInteger.new(count)

          {:error, error} ->
            error
            |> inspect()
            |> SimpleError.new()
        end
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {"lrange", [key | opts]} ->
        {start, stop} = parse_lrange_opts(opts)

        key
        |> Server.Memory.l_range(start, stop)
        |> case do
          {:ok, elements} ->
            Array.new(elements)

          {:error, error} ->
            error
            |> inspect()
            |> SimpleError.new()
        end
        |> Redis.Types.to_string()
        |> then(&:gen_tcp.send(client, &1))

      {command, arguments} ->
        case Server.Command.dispatch(client, command, arguments) do
          :ok ->
            :ok

          {:error, error} ->
            error
            |> inspect()
            |> SimpleError.new()
            |> Redis.Types.to_string()
            |> then(&:gen_tcp.send(client, &1))
        end
    end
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

  defp parse_lrange_opts(opts) do
    [start, stop] =
      opts
      |> Enum.map(&Redis.Types.to_term/1)
      |> Enum.map(&String.to_integer/1)

    {start, stop}
  end
end
