defmodule Redis.Types do
  alias Redis.Types.Implementations
  alias Redis.Types.Protocol

  @type t() :: Protocol.t()

  @prefix_type_mapping [
                         Implementations.Array,
                         Implementations.BulkString,
                         Implementations.SimpleError,
                         Implementations.SimpleString
                       ]
                       |> Map.new(fn type_module -> {type_module.prefix(), type_module} end)

  @spec parse(value :: String.t()) :: {:ok, t(), rest :: String.t()} | {:error, any()}
  def parse(<<prefix::binary-size(1), _rest::binary>> = encoded) do
    with {_, {:ok, type_module}} <- {:type_module, Map.fetch(@prefix_type_mapping, prefix)},
         {_, {:ok, decoded, rest}} <- {:decode, type_module.decode(encoded)} do
      {:ok, decoded, rest}
    else
      {:type_module, :error} ->
        {:error, {:unknown_prefix, prefix}}

      {:decode, {:error, error}} ->
        {:error, {:decode, error}}
    end
  end

  def parse(invalid) when is_binary(invalid) do
    {:error, {:invalid, invalid}}
  end

  @spec parse_value(value :: String.t()) :: {:ok, t()} | {:error, any()}
  def parse_value(value) when is_binary(value) do
    case parse(value) do
      {:ok, value, ""} ->
        {:ok, value}

      {:ok, value, remaining} ->
        {:error, {:remaining, value, remaining}}

      {:error, error} ->
        {:error, error}
    end
  end

  @spec to_string(t()) :: String.t()
  def to_string(value), do: Protocol.to_string(value)

  @spec to_term(t()) :: any()
  def to_term(value), do: Protocol.to_term(value)
end
