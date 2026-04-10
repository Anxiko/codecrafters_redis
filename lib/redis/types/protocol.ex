defprotocol Redis.Types.Protocol do
  def to_term(value)

  def to_string(value)
end
