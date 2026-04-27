defmodule Server.Queue do
  use GenServer

  require Logger
  alias Redis.Types.Implementations.Array
  alias Redis.Types

  @enforce_keys [:blocked_keys]
  defstruct [:blocked_keys]

  @type t() :: %__MODULE__{
          blocked_keys: %{Types.t() => [pid()]}
        }

  def start_link(initial) do
    GenServer.start_link(__MODULE__, initial, name: __MODULE__)
  end

  @impl true
  def init(_initial) do
    {:ok, %__MODULE__{blocked_keys: %{}}}
  end

  @spec block_on(key :: Types.t(), timeout :: non_neg_integer(), client :: pid()) :: :ok
  def block_on(key, timeout, client) do
    GenServer.cast(__MODULE__, {:block_on, key, timeout, client})
  end

  @spec key_pushed(key :: Types.t(), values :: Array.t()) :: :keep | {:update, list(Types.t())}
  def key_pushed(key, %Array{} = array) do
    GenServer.call(__MODULE__, {:key_pushed, key, array})
  end

  @impl true
  def handle_cast({:block_on, key, timeout, client}, %__MODULE__{} = state) do
    if timeout != 0 do
      Process.send_after(self(), {:timeout, key, client}, timeout * 1_000)
    end

    {:noreply, add_blocked(state, key, client)}
  end

  @impl true
  def handle_call({:key_pushed, key, %Array{value: values}}, _from, %__MODULE__{} = state) do
    case Map.fetch(state.blocked_keys, key) do
      {:ok, [_ | _] = clients} ->
        {values, clients} = send_values(values, clients)

        state = %{
          state
          | blocked_keys: Map.put(state.blocked_keys, key, clients)
        }

        {:reply, {:update, values}, state}

      _ ->
        {:reply, :keep, state}
    end
  end

  @impl true
  def handle_info({:timeout, key, client}, %__MODULE__{} = state) do
    send(client, :timeout)

    {:noreply, remove_blocked(state, key, client)}
  end

  @spec add_blocked(state :: t(), key :: Types.t(), client :: pid()) :: t()
  defp add_blocked(
         %__MODULE__{blocked_keys: blocked_keys} = state,
         key,
         client
       ) do
    %{
      state
      | blocked_keys: Map.update(blocked_keys, key, [client], &(&1 ++ [client]))
    }
  end

  @spec remove_blocked(state :: t(), key :: Types.t(), client :: pid()) :: t()
  defp remove_blocked(
         %__MODULE__{blocked_keys: blocked_keys} = state,
         key,
         client
       ) do
    %{
      state
      | blocked_keys: Map.update(blocked_keys, key, [], &(&1 -- [client]))
    }
  end

  defp send_values([value | values], [client | clients]) do
    send(client, {:pop, value})
    send_values(values, clients)
  end

  defp send_values(values, clients) when is_list(values) and is_list(clients) do
    {values, clients}
  end
end
