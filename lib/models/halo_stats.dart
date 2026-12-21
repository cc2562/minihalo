import '../utils/json_parse.dart';

class HaloDashboardStats {
  const HaloDashboardStats({
    this.posts,
    this.visits,
    this.comments,
    this.approvedComments,
    this.upvotes,
    this.users,
  });

  final int? posts;
  final int? visits;
  final int? comments;
  final int? approvedComments;
  final int? upvotes;
  final int? users;

  factory HaloDashboardStats.fromJson(Map<String, dynamic> json) {
    return HaloDashboardStats(
      posts: jsonInt(json['posts']),
      visits: jsonInt(json['visits']),
      comments: jsonInt(json['comments']),
      approvedComments: jsonInt(json['approvedComments']),
      upvotes: jsonInt(json['upvotes']),
      users: jsonInt(json['users']),
    );
  }
}

class HaloCommentStatusCounts {
  const HaloCommentStatusCounts({this.all, this.approved, this.pending});

  final int? all;
  final int? approved;
  final int? pending;

  factory HaloCommentStatusCounts.fromJson(Map<String, dynamic> json) {
    return HaloCommentStatusCounts(
      all: jsonInt(json['all']),
      approved: jsonInt(json['approved']),
      pending: jsonInt(json['pending']),
    );
  }
}
