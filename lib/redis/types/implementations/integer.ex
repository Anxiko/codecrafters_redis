defmodule Redis.Types.Implementations.Integer do
  use Redis.Types.SimpleType,
    prefix: ":",
    type: quote(do: integer()),
    type_guard: :is_integer

  @impl true
  def decode(encoded) when is_binary(encoded) do
    case Integer.parse(encoded) do
      {value, ""} -> {:ok, new(value)}
      _ -> {:error, {:invalid_integer, encoded}}
    end
  end
end
