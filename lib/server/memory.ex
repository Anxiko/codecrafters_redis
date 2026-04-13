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

  @spec push(key :: Redis.Types.t(), values :: list(Redis.Types.t()), push_end :: :left | :right) ::
          {:ok, non_neg_integer()} | {:error, any()}
  def push(key, values, left_or_right) when left_or_right in [:left, :right] do
    Agent.get_and_update(
      __MODULE__,
      &Map.get_and_update(&1, key, fn entry_or_nil ->
        case do_push(entry_or_nil, values, left_or_right) do
          {:ok, entry, count} ->
            {{:ok, count}, entry}

          {:error, {:non_array_push, entry}} = error ->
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
      |> Entry.read()
      |> do_l_range(start, stop)
    end)
  end

  @spec l_len(Redis.Types.t()) :: {:ok, non_neg_integer()} | {:error, any()}
  def l_len(key) do
    now = DateTime.utc_now()

    Agent.get(__MODULE__, fn entries ->
      entries
      |> Map.get(key)
      |> Entry.read(current_datetime: now)
      |> case do
        nil -> {:ok, 0}
        %Array{value: value} -> {:ok, length(value)}
        _ -> {:error, :non_array_len}
      end
    end)
  end

  @spec pop(key :: Redis.Types.t(), count :: non_neg_integer() | nil) ::
          {:ok, Redis.Types.t() | list(Redis.Types.t())} | {:error, any()}
  @spec pop(key :: Redis.Types.t() | nil) ::
          {:ok, Redis.Types.t() | list(Redis.Types.t())} | {:error, any()}
  def pop(key, count \\ nil) when is_nil(count) or (is_integer(count) and count >= 0) do
    now = DateTime.utc_now()

    Agent.get_and_update(__MODULE__, fn entries ->
      Map.get_and_update(entries, key, fn entry ->
        case Entry.read(entry, current_datetime: now) do
          nil ->
            {{:ok, nil}, entry}

          %Array{value: []} when count == nil ->
            {{:ok, nil}, entry}

          %Array{value: [popped | remaining]} = array when count == nil ->
            {{:ok, popped}, %{entry | value: %{array | value: remaining}}}

          %Array{value: []} ->
            {{:ok, []}, entry}

          %Array{value: values} = array ->
            {popped, remain} = Enum.split(values, count)
            {{:ok, popped}, %{entry | value: %{array | value: remain}}}

          _non_array ->
            {{:error, :non_array_pop}, entry}
        end
      end)
    end)
  end

  @spec do_push(entry :: Entry.t() | nil, values :: list(Types.t()), :left | :right) ::
          {:ok, Entry.t(), non_neg_integer()} | {:error, any()}
  defp do_push(nil, new_values, _left_or_right) do
    entry =
      new_values
      |> Array.new()
      |> Entry.new()

    {:ok, entry, length(new_values)}
  end

  defp do_push(%Entry{value: %Array{value: old_values} = array} = entry, new_values, direction) do
    values =
      case direction do
        :right ->
          old_values ++ new_values

        :left ->
          Enum.reverse(new_values) ++ old_values
      end

    entry = %{entry | value: %{array | value: values}}

    {:ok, entry, length(values)}
  end

  defp do_push(%Entry{} = entry, _values, _direction) do
    {:error, {:non_array_push, entry}}
  end

  @spec do_l_range(value :: Redis.Types.t() | nil, start :: integer(), stop :: integer()) ::
          {:ok, list(Redis.Types.t())} | {:error, any()}
  defp do_l_range(nil, _start, _stop), do: {:ok, []}

  defp do_l_range(%Array{value: value}, start, stop) do
    array_length = length(value)
    start = normalize_index(start, array_length)
    stop = normalize_index(stop, array_length)

    {:ok, Enum.slice(value, start..stop//1)}
  end

  defp do_l_range(_value, _start, _stop) do
    {:error, :non_array_range}
  end

  @spec normalize_index(index :: integer(), length :: non_neg_integer()) :: non_neg_integer()
  defp normalize_index(_index, 0), do: 0

  defp normalize_index(index, length) when index < 0 do
    max(index + length, 0)
  end

  defp normalize_index(index, length) when index >= length, do: length - 1

  defp normalize_index(index, _length), do: index
end
