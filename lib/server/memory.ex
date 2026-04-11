defmodule Server.Memory do
  use Agent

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
end
