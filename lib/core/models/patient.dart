class Patient {
  final String id;
  final String name;
  final String? dateOfBirth;
  final String? gender;
  final String? contactNumber;
  final String? deviceId;
  final String? substanceType;
  final String? diagnosisNotes;
  final String? notes;

  Patient({
    required this.id,
    required this.name,
    this.dateOfBirth,
    this.gender,
    this.contactNumber,
    this.deviceId,
    this.substanceType,
    this.diagnosisNotes,
    this.notes,
  });

  factory Patient.fromJson(Map<String, dynamic> json) {
    String pName = '';
    if (json.containsKey('name') && json['name'] != null) {
      pName = json['name'].toString();
    } else {
      final first = json['first_name'] ?? '';
      final last = json['last_name'] ?? '';
      pName = '$first $last'.trim();
      if (pName.isEmpty) pName = 'Unnamed Patient';
    }

    return Patient(
      id: json['id']?.toString() ?? json['patient_id']?.toString() ?? '',
      name: pName,
      dateOfBirth: json['date_of_birth'] ?? json['dateOfBirth'],
      gender: json['gender'],
      contactNumber: json['contact_number'] ?? json['phone'] ?? json['contactNumber'],
      deviceId: json['device_id'] ?? json['deviceId'],
      substanceType: json['substance_type'] ?? json['substanceType'],
      diagnosisNotes: json['diagnosis_notes'] ?? json['diagnosisNotes'],
      notes: json['notes'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (dateOfBirth != null) 'date_of_birth': dateOfBirth,
      if (gender != null) 'gender': gender,
      if (contactNumber != null) 'contact_number': contactNumber,
      if (deviceId != null) 'device_id': deviceId,
      if (substanceType != null) 'substance_type': substanceType,
      if (diagnosisNotes != null) 'diagnosis_notes': diagnosisNotes,
      if (notes != null) 'notes': notes,
    };
  }
}
