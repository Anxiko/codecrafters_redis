defmodule Server.Memory do
  use Agent

  alias Redis.Types
  alias Redis.Types.Implementations.Array
  alias Server.Entry

  @spec start_link(initial :: map()) :: {:ok, pid()} | {:error, any()}
  def start_link(initial) do
    Agent.start_link(fn -> initial end, name: __MODULE__)
  end

  @spec get(key :: Redis.Types.t(), opts :: Keyword.t()) :: Redis.Types.t() | nil
  @spec get(key :: Redis.Types.t()) :: Redis.Types.t() | nil
  def get(key, opts \\ []) do
    Agent.get(__MODULE__, fn entries ->
      entries
      |> Map.get(key)
      |> Server.Entry.read(opts)
    end)
  end

  @spec set(key :: Redis.Types.t(), value :: Redis.Types.t(), opts :: Keyword.t()) :: :ok
  @spec set(key :: Redis.Types.t(), value :: Redis.Types.t()) :: :ok
  def set(key, value, opts \\ []) do
    Agent.update(__MODULE__, fn entries ->
      value
      |> Server.Entry.new(opts)
      |> then(&Map.put(entries, key, &1))
    end)
  end

  @spec r_push(key :: Redis.Types.t(), values :: list(Redis.Types.t())) ::
          {:ok, non_neg_integer()} | {:error, any()}
  def r_push(key, values) do
    Agent.get_and_update(
      __MODULE__,
      &Map.get_and_update(&1, key, fn entry_or_nil ->
        case do_r_push(entry_or_nil, values) do
          {:ok, entry, count} ->
            {{:ok, count}, entry}

          {:error, {:non_array_rpush, entry}} = error ->
            {error, entry}
        end
      end)
    )
  end

  @spec l_range(Redis.Types.t(), integer(), integer()) ::
          {:ok, list(Redis.Types.t())} | {:error, any()}
  def l_range(key, start, stop) when is_integer(start) and is_integer(stop) do
    Agent.get(__MODULE__, fn entries ->
      entries
      |> Map.get(key)
      |> do_l_range(start, stop)
    end)
  end

  @spec do_r_push(entry :: Entry.t() | nil, values :: list(Types.t())) ::
          {:ok, Entry.t(), non_neg_integer()} | {:error, any()}
  defp do_r_push(nil, new_values) do
    entry =
      new_values
      |> Array.new()
      |> Entry.new()

    {:ok, entry, length(new_values)}
  end

  defp do_r_push(%Entry{value: %Array{value: old_values} = array} = entry, new_values) do
    values = old_values ++ new_values

    entry = %{entry | value: %{array | value: values}}

    {:ok, entry, length(values)}
  end

  defp do_r_push(%Entry{} = entry, _values) do
    {:error, {:non_array_rpush, entry}}
  end

  @spec do_l_range(entry :: Entry.t() | nil, start :: integer(), stop :: integer()) ::
          {:ok, list(Redis.Types.t())} | {:error, any()}
  defp do_l_range(nil, _start, _stop), do: {:ok, []}

  defp do_l_range(%Entry{value: %Array{value: value}}, start, stop)
       when 0 <= start and start <= stop do
    {:ok, Enum.slice(value, start..stop)}
  end

  defp do_l_range(%Entry{value: %Array{}}, _start, _stop) do
    {:ok, []}
  end

  defp do_l_range(%Entry{} = entry, _start, _stop) do
    {:error, {:non_array_lrange, entry}}
  end
end
