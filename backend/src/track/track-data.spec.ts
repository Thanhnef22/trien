import { packTrack, trackSchema, unpackTrack } from './track-data';

const T = Date.UTC(2026, 11, 28);
const track = {
  legs: [
    [T, T + 10_000],
    [T + 20_000, T + 30_000],
  ],
  points: [
    [0, 21, 105.8, 10.5, 5, T],
    [1, 21.001, 105.8, null, null, T + 20_000],
  ],
};
const accepts = (changes: object) =>
  trackSchema.safeParse({ ...track, ...changes }).success;

describe('trackSchema', () => {
  it('nhận buổi tập hợp lệ, kể cả không có điểm nào', () => {
    expect(accepts({})).toBe(true);
    expect(accepts({ points: [] })).toBe(true);
  });

  it.each([
    ['không có chặng', { legs: [] }],
    ['chặng kết thúc trước khi bắt đầu', { legs: [[T, T - 1]] }],
    [
      'chặng chồng nhau',
      {
        legs: [
          [T, T + 10],
          [T + 9, T + 20],
        ],
      },
    ],
    ['tổng thời gian quá lớn so với cột integer', { legs: [[T, T + 2 ** 31]] }],
    ['thời điểm ngoài khoảng hợp lý', { legs: [[-1, 5]] }],
    ['điểm thuộc chặng không có', { points: [[2, 21, 105, null, 5, T]] }],
    ['vĩ độ 91', { points: [[0, 91, 105, null, 5, T]] }],
    ['kinh độ 181', { points: [[0, 21, 181, null, 5, T]] }],
    ['sai số âm', { points: [[0, 21, 105, null, -1, T]] }],
    ['giờ lẻ', { points: [[0, 21, 105, null, 5, T + 0.5]] }],
    ['thiếu một cột', { points: [[0, 21, 105, null, 5]] }],
  ])('từ chối %s', (_, changes) => {
    expect(accepts(changes)).toBe(false);
  });
});

it('nén rồi giải nén ra đúng dữ liệu', () => {
  const unpacked = unpackTrack(packTrack(trackSchema.parse(track)));
  expect(unpacked.legs).toEqual(track.legs);
  expect(unpacked.points[1]).toEqual({
    leg: 1,
    lat: 21.001,
    lng: 105.8,
    altitude: null,
    accuracy: null,
    timeMs: T + 20_000,
  });
});
