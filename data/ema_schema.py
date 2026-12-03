from django.core.exceptions import ValidationError


def validate_questionnaire(questions):
    if not isinstance(questions, list) or not questions:
        raise ValidationError('Questions must be a non-empty list.')
    seen = set()
    kinds = {'text', 'integer', 'decimal', 'boolean', 'single_choice', 'multiple_choice'}
    for q in questions:
        if not isinstance(q, dict): raise ValidationError('Each question must be an object.')
        key, label, kind = q.get('id'), q.get('label'), q.get('type')
        if not isinstance(key, str) or not key.strip() or key in seen or not isinstance(label, str) or not label.strip() or kind not in kinds:
            raise ValidationError('Every question needs a unique ID, label, and supported type.')
        if 'required' in q and not isinstance(q['required'], bool): raise ValidationError('Required must be true or false.')
        seen.add(key)
        for bound in ('min', 'max'):
            if bound in q and (kind not in ('integer', 'decimal') or isinstance(q[bound], bool) or not isinstance(q[bound], (int, float))):
                raise ValidationError('Numeric limits must be numbers on numeric questions.')
        if 'min' in q and 'max' in q and q['min'] > q['max']: raise ValidationError('Minimum cannot exceed maximum.')
        if kind in ('single_choice', 'multiple_choice'):
            options = q.get('options')
            if not isinstance(options, list) or not options or not all(isinstance(o, dict) and isinstance(o.get('value'), str) and o['value'] and isinstance(o.get('label'), str) and o['label'].strip() for o in options):
                raise ValidationError('Choice options need non-empty string values and labels.')
            values = [o['value'] for o in options]
            if len(values) != len(set(values)): raise ValidationError('Choice option values must be unique.')
