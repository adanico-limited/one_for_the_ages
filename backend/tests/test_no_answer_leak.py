from ofta_core.api.sessions import QuestionResponse


def test_question_response_does_not_carry_the_answer():
    assert "correct_answer" not in QuestionResponse.model_fields
