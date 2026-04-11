defmodule Redis.Types.Behaviour do
  alias Redis.Types

  @type t() :: module()

  @callback decode(encoded :: String.t()) ::
              {:ok, Types.t(), rest :: String.t()} | {:error, any()}

  @callback prefix() :: String.t()
end
