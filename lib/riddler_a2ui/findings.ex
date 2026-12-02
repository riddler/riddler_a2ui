defmodule RiddlerA2UI.Findings do
  @moduledoc false

  # A submit's findings as the value a surface's questions check: one
  # A2UI validation result per question, `%{"valid" => true}` for a question
  # with no finding, and the first finding for one with any.

  alias Riddler.Finding

  @spec normalize(term()) :: {:ok, [map()]} | {:error, :not_findings}
  def normalize(findings) when is_list(findings) do
    if Enum.all?(findings, &finding?/1),
      do: {:ok, Enum.map(findings, &data_form/1)},
      else: {:error, :not_findings}
  end

  def normalize(_findings), do: {:error, :not_findings}

  @spec to_data_model([String.t()], [map()]) :: {map(), [map()]}
  def to_data_model(question_keys, findings) do
    valid = Map.new(question_keys, &{&1, %{"valid" => true}})

    {value, unmapped} =
      Enum.reduce(findings, {valid, []}, fn finding, {value, unmapped} ->
        key = finding["element_key"]

        case value do
          %{^key => %{"valid" => true}} ->
            {Map.put(value, key, result(finding)), unmapped}

          %{^key => _first} ->
            {value, [entry(finding, "the question already shows a finding") | unmapped]}

          _no_question ->
            {value, [entry(finding, "the finding names no question on this screen") | unmapped]}
        end
      end)

    {value, Enum.reverse(unmapped)}
  end

  defp result(finding) do
    message =
      case finding["author_message"] do
        text when is_binary(text) -> text
        _none -> finding["message"]
      end

    %{"valid" => false, "code" => finding["code"], "message" => message}
  end

  defp entry(finding, reason) do
    key = finding["element_key"]

    %{
      "key" => if(is_binary(key), do: key),
      "type" => "finding",
      "reason" => reason <> " (" <> finding["code"] <> ")"
    }
  end

  defp finding?(%Finding{code: code, message: message}),
    do: is_binary(code) and is_binary(message)

  defp finding?(%{"code" => code, "message" => message}),
    do: is_binary(code) and is_binary(message)

  defp finding?(_other), do: false

  defp data_form(%Finding{} = finding) do
    %{
      "code" => finding.code,
      "message" => finding.message,
      "element_key" => finding.element_key,
      "author_message" => finding.author_message
    }
  end

  defp data_form(%{} = finding), do: finding
end
