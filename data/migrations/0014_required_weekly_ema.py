from django.db import migrations


SECTIONS = {
    'q1': 'Craving & coping', 'q2': 'Craving & coping', 'q3': 'Craving & coping', 'q6': 'Craving & coping',
    'q7': 'Emotional well-being', 'q8': 'Emotional well-being', 'q9': 'Emotional well-being', 'q11': 'Emotional well-being',
    'q12': 'Sleep & physical health', 'q14': 'Sleep & physical health', 'q16': 'Sleep & physical health', 'q20': 'Sleep & physical health',
    'q23': 'Recovery & support', 'q25': 'Recovery & support', 'q33': 'Recovery & support',
}


def create_required_version(apps, schema_editor):
    Questionnaire = apps.get_model('data', 'EMAQuestionnaire')
    previous = Questionnaire.objects.filter(title='Weekly Patient Self-Report', version='1').first()
    if previous is None:
        raise RuntimeError('The original weekly questionnaire is missing; cannot create version 2.')
    questions = [{**question, 'required': True, 'section': SECTIONS.get(question['id'], '')} for question in previous.questions]
    if len(questions) != 15 or {q['id'] for q in questions} != set(SECTIONS):
        raise RuntimeError('The original weekly questionnaire does not match the expected 15 questions.')
    replacement, created = Questionnaire.objects.get_or_create(
        title=previous.title, version='2', defaults={'questions': questions, 'is_active': True, 'available_to_all': True},
    )
    if not created and (replacement.questions != questions or not replacement.is_active or not replacement.available_to_all):
        raise RuntimeError('An incompatible version 2 questionnaire already exists; refusing to replace it.')
    previous.is_active = False
    previous.save(update_fields=['is_active'])


class Migration(migrations.Migration):
    dependencies = [('data', '0013_seed_weekly_ema')]
    operations = [migrations.RunPython(create_required_version, migrations.RunPython.noop)]
