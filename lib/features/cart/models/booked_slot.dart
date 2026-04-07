/// A selected appointment slot (day + time) attached to a treatment or package.
class BookedSlot {
  const BookedSlot({
    required this.day,
    required this.date,
    required this.timeSlot,
    required this.period,
  });

  /// e.g. "Today", "Tomorrow", "Mon"
  final String day;

  /// e.g. "19 Feb"
  final String date;

  /// e.g. "6:00 AM - 7:00 AM"
  final String timeSlot;

  /// e.g. "Morning", "Afternoon", "Evening"
  final String period;

  String get display => '$day, $date · $timeSlot';

  Map<String, dynamic> toJson() => {
        'day': day,
        'date': date,
        'timeSlot': timeSlot,
        'period': period,
      };

  factory BookedSlot.fromJson(Map<String, dynamic> json) => BookedSlot(
        day: json['day'] as String,
        date: json['date'] as String,
        timeSlot: json['timeSlot'] as String,
        period: json['period'] as String,
      );
}
