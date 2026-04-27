defmodule Server.Memory do
  use Agent

  alias Redis.Types
  alias Types.Implementations.Array
  alias Server.Entry
  alias Server.Queue

  @type read_opts() :: [now: DateTime.t(), mapper: (Types.t() | nil -> any())]
  @type write_opts() :: [now: DateTime.t(), expiration: Entry.duration() | nil]

  @spec start_link(initial :: map()) :: {:ok, pid()} | {:error, any()}
  def start_link(initial) do
    Agent.start_link(fn -> initial end, name: __MODULE__)
  end

  @spec get(key :: Types.t(), opts :: read_opts()) :: Types.t() | nil
  @spec get(key :: Types.t()) :: Types.t() | nil
  def get(key, opts \\ []) do
    read_key(key, opts)
  end

  @spec set(
          key :: Types.t(),
          value :: Types.t(),
          opts :: write_opts()
        ) :: :ok
  @spec set(key :: Types.t(), value :: Types.t()) :: :ok
  def set(key, value, opts \\ []) do
    write_key(key, value, opts)
  end

  @spec push(
          key :: Types.t(),
          values :: list(Types.t()),
          push_end :: :left | :right,
          opts :: write_opts()
        ) ::
          {:ok, non_neg_integer()} | {:error, any()}
  @spec push(
          key :: Types.t(),
          values :: list(Types.t()),
          push_end :: :left | :right
        ) ::
          {:ok, non_neg_integer()} | {:error, any()}
  def push(key, values, left_or_right, opts \\ []) when left_or_right in [:left, :right] do
    update_key(
      key,
      fn
        nil ->
          {{:ok, length(values)}, process_blocked_pops(key, Array.new(values))}

        %Array{value: old_values} ->
          values =
            case left_or_right do
              :right ->
                old_values ++ values

              :left ->
                Enum.reverse(values) ++ old_values
            end

          {{:ok, length(values)}, process_blocked_pops(key, Array.new(values))}

        _non_array_entry ->
          {{:error, :non_array_push}, :keep}
      end,
      opts
    )
  end

  @spec l_range(Types.t(), integer(), integer(), opts :: Keyword.t()) ::
          {:ok, list(Types.t())} | {:error, any()}
  @spec l_range(Types.t(), integer(), integer()) ::
          {:ok, list(Types.t())} | {:error, any()}
  def l_range(key, start, stop, opts \\ []) when is_integer(start) and is_integer(stop) do
    mapper = fn
      nil ->
        {:ok, []}

      %Array{value: values} ->
        array_length = length(values)
        start = normalize_index(start, array_length)
        stop = normalize_index(stop, array_length)

        {:ok, Enum.slice(values, start..stop//1)}

      _non_array_value ->
        {:error, :non_array_range}
    end

    read_key(key, Keyword.put(opts, :mapper, mapper))
  end

  @spec l_len(Types.t(), opts :: Keyword.t()) :: {:ok, non_neg_integer()} | {:error, any()}
  @spec l_len(Types.t()) :: {:ok, non_neg_integer()} | {:error, any()}
  def l_len(key, opts \\ []) do
    mapper = fn
      nil -> {:ok, 0}
      %Array{value: value} -> {:ok, length(value)}
      _ -> {:error, :non_array_len}
    end

    read_key(key, Keyword.put(opts, :mapper, mapper))
  end

  @spec pop(key :: Types.t(), count :: non_neg_integer() | nil, opts :: write_opts()) ::
          {:ok, Types.t() | list(Types.t())} | {:error, any()}
  @spec pop(key :: Types.t(), count :: non_neg_integer() | nil) ::
          {:ok, Types.t() | list(Types.t())} | {:error, any()}
  def pop(key, count, opts \\ []) do
    mapper = fn
      nil ->
        {{:ok, nil}, :keep}

      %Array{value: []} when count == nil ->
        {{:ok, nil}, :keep}

      %Array{value: [popped | remaining]} = array when count == nil ->
        {{:ok, popped}, %{array | value: remaining}}

      %Array{value: []} ->
        {{:ok, []}, :keep}

      %Array{value: values} = array ->
        {popped, remain} = Enum.split(values, count)
        {{:ok, popped}, %{array | value: remain}}

      _non_array ->
        {{:error, :non_array_pop}, :keep}
    end

    update_key(key, mapper, opts)
  end

  @spec blocking_pop(key :: Types.t(), timeout :: non_neg_integer() | nil, opts :: read_opts()) ::
          {:ok, Types.t()} | :blocked

  @spec blocking_pop(key :: Types.t(), timeout :: non_neg_integer() | nil) ::
          {:ok, Types.t()} | :blocked
  def blocking_pop(key, timeout, opts \\ []) do
    client = self()

    update_key(
      key,
      fn
        %Array{value: [value | values]} = array ->
          {{:ok, value}, %{array | value: values}}

        _ ->
          Queue.block_on(key, timeout, client)
          {:blocked, :keep}
      end,
      opts
    )
  end

  @spec read_key(
          key :: Types.t(),
          opts :: [now: DateTime.t(), mapper: (Types.t() | nil -> result)]
        ) :: result
        when result: any()
  defp read_key(key, opts) do
    opts = Keyword.validate!(opts, [:mapper, :now])
    mapper = Keyword.get(opts, :mapper, & &1)
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    Agent.get(__MODULE__, fn entries ->
      entries
      |> Map.get(key)
      |> Entry.validate(now: now)
      |> Entry.read()
      |> mapper.()
    end)
  end

  @spec write_key(
          key :: Types.t(),
          value :: Types.t(),
          opts :: [now: DateTime.t(), expiration: Entry.duration() | nil]
        ) :: :ok
  defp write_key(key, value, opts) do
    opts =
      opts
      |> Keyword.validate!([:now, :expiration])
      |> Keyword.put_new_lazy(:now, &DateTime.utc_now/0)

    Agent.update(__MODULE__, fn entries ->
      value
      |> Entry.new(opts)
      |> then(&Map.put(entries, key, &1))
    end)
  end

  @spec update_key(
          key :: Types.t(),
          (Types.t() | nil -> {result, value}),
          write_opts()
        ) :: result
        when result: any(), value: Types.t() | Entry.t() | nil

  @spec update_key(
          key :: Types.t(),
          mapper :: (Types.t() | nil -> {result, entry}),
          opts :: [now: DateTime.t()]
        ) :: result
        when result: any(), entry: Types.t() | Entry.t() | :keep | nil
  defp update_key(key, mapper, opts) do
    opts =
      opts
      |> Keyword.validate!([:now, :expiration])
      |> Keyword.put_new_lazy(:now, &DateTime.utc_now/0)

    Agent.get_and_update(__MODULE__, fn entries ->
      Map.get_and_update(entries, key, fn entry ->
        entry =
          Entry.validate(entry, Keyword.take(opts, [:now]))

        {result, new_entry} =
          entry
          |> Entry.read()
          |> mapper.()

        new_entry =
          case {new_entry, entry} do
            # Remove the existing entry (or mark as deleted)
            {nil, _entry} ->
              # TODO: remove entry from map instead, mark as deleted?
              nil

            # Keep entry as-is (even if nil)
            {:keep, entry} ->
              entry

            # Replace/insert new entry
            {%Entry{} = new_entry, _entry} ->
              new_entry

            # Update value in existing entry
            {value, %Entry{} = entry} ->
              %{entry | value: value}

            # Create new entry with value
            {value, nil} ->
              Entry.new(value, opts)
          end

        {result, new_entry}
      end)
    end)
  end

  @spec normalize_index(index :: integer(), length :: non_neg_integer()) :: non_neg_integer()
  defp normalize_index(_index, 0), do: 0

  defp normalize_index(index, length) when index < 0 do
    max(index + length, 0)
  end

  defp normalize_index(index, length) when index >= length, do: length - 1

  defp normalize_index(index, _length), do: index

  defp process_blocked_pops(key, %Array{} = array) do
    case Queue.key_pushed(key, array) do
      :keep ->
        array

      {:update, values} ->
        %{array | value: values}
    end
  end
end
